# frozen_string_literal: true

require_relative "config"
require_relative "deploy_guard"
require_relative "error"
require_relative "repo_root"

module GitDockerRelease
  class KamalGuard
    def self.run!(root: nil)
      new(root: root).run!
    end

    def initialize(root: nil)
      @root = File.expand_path(root || RepoRoot.detect)
      @config = Config.load(@root)
    end

    def run!
      command = ENV["KAMAL_COMMAND"].to_s.strip
      unless command == "deploy"
        puts "kamal-guard: skip (KAMAL_COMMAND=#{command.inspect}, only enforce deploy)"
        return nil
      end

      destination = ENV["KAMAL_DESTINATION"].to_s.strip
      if destination.empty?
        raise Error, "KAMAL_DESTINATION is unset — refuse to proceed without an explicit Kamal destination"
      end

      result = DeployGuard.verify!(root: @root, config: @config, destination: destination)
      puts "kamal-guard ok: branch=#{result.branch} tag=#{result.tag} destination=#{result.destination}"
      result
    end
  end
end
