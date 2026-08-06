# frozen_string_literal: true

require "open3"
require "shellwords"
require "dotenv"
require_relative "app_version_sync"
require_relative "ci_history"
require_relative "config"
require_relative "deploy_guard"
require_relative "error"
require_relative "repo_root"

module GitDockerRelease
  class KamalReleaseRunner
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

        result = DeployGuard.verify!(root: @root, config: @config)
        ensure_ci_is_fresh!(result.branch, git!("rev-parse", "HEAD")) unless ci_skip?

        if sync_app_version?
          AppVersionSync.sync!(root: @root, destination: result.destination, tag: result.tag)
        end

        run_kamal_deploy!(result.destination, result.tag)

        remote = @config.dig("git", "remote") || "origin"
        run_cmd!("git push #{remote} #{result.branch}") if @config.dig("git", "push_branch")
        run_cmd!("git push #{remote} #{result.tag}") if @config.dig("git", "push_tag")

        puts "Kamal release completed for #{result.tag} → #{result.destination}"
      end
    end

    private

    def load_env_file
      rel = @config["env_file"]
      return if rel.nil? || rel.to_s.empty?

      path = File.join(@root, rel.to_s)
      Dotenv.load(path) if File.exist?(path)
    end

    def ci_skip?
      @config.dig("ci", "skip") == true
    end

    def sync_app_version?
      val = @config.dig("kamal", "sync_app_version")
      val.nil? ? true : val == true
    end

    def ensure_ci_is_fresh!(branch, head_sha)
      last_success_sha = CiHistory.last_successful_commit_for_branch(branch)
      return if last_success_sha == head_sha

      cmd = @config.dig("ci", "command") || "bin/ci"
      puts "CI is stale for #{branch}; running #{cmd}"
      ok = system(cmd)
      raise Error, "#{cmd} failed, aborting release" unless ok
    end

    def run_kamal_deploy!(destination, tag)
      base = @config.dig("kamal", "command") || "bundle exec kamal"
      cmd = "#{base} deploy -d #{Shellwords.escape(destination)} --version #{Shellwords.escape(tag)}"
      run_cmd!(cmd)
    end

    def git!(*args)
      stdout, stderr, status = Open3.capture3("git", *args)
      raise Error, stderr.strip unless status.success?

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

      raise Error, "Command failed: #{display}"
    end
  end
end
