# frozen_string_literal: true

require "open3"
require "shellwords"
require "dotenv"
require_relative "ci_history"
require_relative "config"
require_relative "repo_root"

module GitDockerRelease
  class ReleaseRunner
    RC_TAG_PATTERN = /^v\d+\.\d+\.\d+rc\d+$/
    PROD_TAG_PATTERN = /^v\d+\.\d+\.\d+$/

    def self.run!(root: nil)
      new(root: root).run!
    end

    def initialize(root: nil)
      @root = File.expand_path(root || RepoRoot.detect)
      @config = Config.load(@root)
    end

    def run!
      Dir.chdir(@root) do
        load_env_file

        branch = current_branch
        ensure_supported_branch!(branch)

        head_sha = git!("rev-parse", "HEAD")
        tags = tags_for_head
        tag = select_tag_for_branch(branch, tags)
        raise "No valid release tag found on HEAD for #{branch}" if tag.nil?

        ensure_ci_is_fresh!(branch, head_sha) unless ci_skip?

        if @config.dig("docker", "prune_before_build")
          run_cmd!('docker system prune -f --filter "until=168h"', allow_failure: true)
        end

        run_assets!(tag)

        image_repo = resolved_image_repo
        image_ref = "#{image_repo}:#{tag}"

        docker_login!
        prepare_docker_context!
        build_image!(image_ref)
        run_cmd!("docker push #{image_ref}")

        remote = @config.dig("git", "remote") || "origin"
        run_cmd!("git push #{remote} #{branch}") if @config.dig("git", "push_branch")
        run_cmd!("git push #{remote} #{tag}") if @config.dig("git", "push_tag")

        puts "Release completed for #{tag}"
      end
    end

    private

    def load_env_file
      rel = @config["env_file"]
      return if rel.nil? || rel.to_s.empty?

      path = File.join(@root, rel.to_s)
      Dotenv.load(path) if File.exist?(path)
    end

    def rc_branch
      @config.dig("branches", "rc") || "staging"
    end

    def production_branch
      @config.dig("branches", "production") || "master"
    end

    def ci_skip?
      @config.dig("ci", "skip") == true
    end

    def ensure_supported_branch!(branch)
      allowed = [ rc_branch, production_branch ].uniq
      return if allowed.include?(branch)

      raise "Releases can only run from #{allowed.join(' or ')} (current: #{branch})"
    end

    def ensure_ci_is_fresh!(branch, head_sha)
      last_success_sha = CiHistory.last_successful_commit_for_branch(branch)
      return if last_success_sha == head_sha

      cmd = @config.dig("ci", "command") || "bin/ci"
      puts "CI is stale for #{branch}; running #{cmd}"
      ok = system(cmd)
      raise "#{cmd} failed, aborting release" unless ok
    end

    def select_tag_for_branch(branch, tags)
      if branch == rc_branch
        tags.find { |t| t.match?(RC_TAG_PATTERN) }
      else
        tags.find { |t| t.match?(PROD_TAG_PATTERN) && !t.include?("rc") }
      end
    end

    def tags_for_head
      output = git!("tag", "--points-at", "HEAD")
      output.split("\n").map(&:strip).reject(&:empty?)
    end

    def run_assets!(tag)
      cmd = @config.dig("assets", "command")
      raise "Configure assets.command in .release.yml" if cmd.nil? || cmd.to_s.empty?

      env = interpolate_env(@config.dig("assets", "env") || {}, tag)
      run_cmd!(cmd, env: env)
    end

    def interpolate_env(hash, tag)
      hash.to_h do |k, v|
        val = v.to_s.gsub("{{tag}}", tag)
        [ k.to_s, val ]
      end
    end

    def prepare_docker_context!
      prep = @config.dig("docker", "prepare_command")
      return if prep.nil? || prep.to_s.empty?

      run_cmd!(prep.to_s)
    end

    def build_image!(image_ref)
      tag_file = @config.dig("base_image", "tag_file") || ".docker-base-image-tag"
      base_repo = @config.dig("base_image", "repo")
      base_tag = File.read(File.join(@root, tag_file)).strip

      ctx_rel = @config.dig("docker", "context") || "."
      ctx = File.expand_path(ctx_rel, @root)
      extra = Array(@config.dig("docker", "extra_build_args"))

      argv = [
        "docker", "build",
        "--build-arg", "BASE_IMAGE_REPO=#{base_repo}",
        "--build-arg", "BASE_IMAGE_TAG=#{base_tag}"
      ]
      extra.each do |a|
        argv << "--build-arg" << a.to_s
      end
      argv << "-t" << image_ref << ctx
      run_cmd!(argv)
    end

    def docker_login!
      registry = @config["registry"] || "ghcr.io"
      token = ENV["GHCR_TOKEN"] || ENV["GITHUB_TOKEN"]
      username = ENV["GHCR_USERNAME"] || ENV["GITHUB_ACTOR"]
      raise "Set GHCR_TOKEN (or GITHUB_TOKEN) for #{registry} login" if token.to_s.empty?
      raise "Set GHCR_USERNAME (or GITHUB_ACTOR) for #{registry} login" if username.to_s.empty?

      cmd = %(printf "%s" "#{shell_escape(token)}" | docker login #{registry} -u "#{shell_escape(username)}" --password-stdin)
      run_cmd!(cmd)
    end

    def resolved_image_repo
      override = @config["image"]
      return override.to_s.strip if override && !override.to_s.strip.empty?

      remote = git!("remote", "get-url", @config.dig("git", "remote") || "origin")
      owner, repo = parse_owner_repo(remote)
      registry = @config["registry"] || "ghcr.io"
      "#{registry}/#{owner.downcase}/#{repo.downcase}"
    end

    def parse_owner_repo(remote)
      cleaned = remote.sub(%r{\Agit@github\.com:}, "").sub(%r{\Ahttps://github\.com/}, "").sub(/\.git\z/, "")
      parts = cleaned.split("/")
      raise "Unable to infer owner/repo from origin remote: #{remote}" unless parts.length >= 2

      [ parts[-2], parts[-1] ]
    end

    def current_branch
      git!("branch", "--show-current")
    end

    def git!(*args)
      stdout, stderr, status = Open3.capture3("git", *args)
      raise stderr.strip unless status.success?

      stdout.strip
    end

    def run_cmd!(command, env: {}, allow_failure: false)
      display = command.is_a?(Array) ? Shellwords.join(command) : command
      puts "-> #{display}"

      ok =
        if command.is_a?(Array)
          system(env.transform_keys(&:to_s), *command)
        else
          system(env.transform_keys(&:to_s), command)
        end
      return if ok
      return if allow_failure

      raise "Command failed: #{display}"
    end

    def shell_escape(value)
      value.to_s.gsub(/["\\$`]/, '\\\\\\0')
    end
  end
end
