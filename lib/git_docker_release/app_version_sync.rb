# frozen_string_literal: true

require "yaml"
require_relative "error"

module GitDockerRelease
  # Updates env.clear.APP_VERSION in config/deploy.<destination>.yml surgically
  # (line-based) so surrounding comments and formatting are preserved when possible.
  class AppVersionSync
    def self.sync!(root:, destination:, tag:)
      new(root: root, destination: destination, tag: tag).sync!
    end

    def initialize(root:, destination:, tag:)
      @root = root
      @destination = destination
      @tag = tag
    end

    def sync!
      path = File.join(@root, "config", "deploy.#{@destination}.yml")
      raise Error, "Missing #{path}" unless File.file?(path)

      original = File.read(path)
      updated = update_app_version(original)
      return false if updated == original

      File.write(path, updated)
      puts "Updated APP_VERSION to #{@tag} in config/deploy.#{@destination}.yml"
      puts "Remember to commit this APP_VERSION bump when convenient (not auto-committed)."
      true
    end

    private

    def update_app_version(content)
      cfg = YAML.safe_load(content, permitted_classes: [], permitted_symbols: [], aliases: true) || {}
      current = cfg.dig("env", "clear", "APP_VERSION")
      if current.nil?
        raise Error, "Set env.clear.APP_VERSION in config/deploy.#{@destination}.yml before release"
      end

      return content if current.to_s.strip == @tag.to_s

      lines = content.lines
      idx = lines.index { |line| line.match?(/\A[[:space:]]*APP_VERSION:[[:space:]]*/) }
      raise Error, "Could not find APP_VERSION line in config/deploy.#{@destination}.yml" if idx.nil?

      indent = lines[idx][/^\s*/]
      lines[idx] = "#{indent}APP_VERSION: #{@tag}\n"
      lines.join
    end
  end
end
