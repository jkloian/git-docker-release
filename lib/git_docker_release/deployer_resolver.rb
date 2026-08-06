# frozen_string_literal: true

require_relative "error"

module GitDockerRelease
  class DeployerResolver
    ALLOWED = %w[docker kamal].freeze

    def self.resolve!(config)
      new(config).resolve!
    end

    def initialize(config)
      @config = config
    end

    def resolve!
      raw = @config["deployer"]
      value = raw.nil? ? "" : raw.to_s.strip

      if value.empty?
        raise Error, "Set deployer: docker or deployer: kamal in .release.yml"
      end

      unless ALLOWED.include?(value)
        raise Error, "Invalid deployer: #{raw.inspect} (expected docker or kamal)"
      end

      puts "Release path: #{value}"
      value
    end
  end
end
