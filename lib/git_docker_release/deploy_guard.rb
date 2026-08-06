# frozen_string_literal: true

require "open3"
require_relative "config"
require_relative "error"
require_relative "repo_root"

module GitDockerRelease
  class DeployGuard
    RC_TAG_PATTERN = /^v\d+\.\d+\.\d+rc\d+$/
    PROD_TAG_PATTERN = /^v\d+\.\d+\.\d+$/

    Result = Struct.new(:branch, :tag, :destination, :release_kind, keyword_init: true)

    def self.verify!(root: nil, config: nil, destination: nil)
      new(root: root, config: config).verify!(destination: destination)
    end

    def initialize(root: nil, config: nil)
      @root = File.expand_path(root || RepoRoot.detect)
      @config = config || Config.load(@root)
    end

    # When destination is nil, derive it from the branch map (release path).
    # When destination is provided (kamal-guard), require it matches the branch map.
    def verify!(destination: nil)
      Dir.chdir(@root) do
        branch = current_branch
        ensure_supported_branch!(branch)

        tags = tags_for_head
        tag = select_tag_for_branch(branch, tags)
        raise Error, "No valid release tag found on HEAD for #{branch}" if tag.nil?

        expected = destination_for_branch(branch)
        if destination.nil? || destination.to_s.strip.empty?
          dest = expected
        else
          dest = destination.to_s.strip
          unless dest == expected
            raise Error, "Destination #{dest.inspect} does not match branch #{branch.inspect} " \
                         "(expected #{expected.inspect})"
          end
        end

        Result.new(
          branch: branch,
          tag: tag,
          destination: dest,
          release_kind: branch == rc_branch ? :rc : :production
        )
      end
    end

    def rc_branch
      @config.dig("branches", "rc") || "staging"
    end

    def production_branch
      @config.dig("branches", "production") || "master"
    end

    def destination_for_branch(branch)
      if branch == rc_branch
        @config.dig("kamal", "destinations", "rc") || "staging"
      elsif branch == production_branch
        @config.dig("kamal", "destinations", "production") || "production"
      else
        raise Error, "No Kamal destination mapped for branch #{branch.inspect}"
      end
    end

    private

    def ensure_supported_branch!(branch)
      allowed = [ rc_branch, production_branch ].uniq
      return if allowed.include?(branch)

      raise Error, "Releases can only run from #{allowed.join(' or ')} (current: #{branch})"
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

    def current_branch
      git!("branch", "--show-current")
    end

    def git!(*args)
      stdout, stderr, status = Open3.capture3("git", *args)
      raise Error, stderr.strip unless status.success?

      stdout.strip
    end
  end
end
