# frozen_string_literal: true

require "yaml"
require_relative "repo_root"

module GitDockerRelease
  class Config
    DEFAULTS = {
      "branches" => {
        "rc" => "staging",
        "production" => "master"
      },
      "registry" => "ghcr.io",
      "image" => nil,
      "base_image" => {
        "repo" => "ghcr.io/jkloian/rails-react-base",
        "tag_file" => ".docker-base-image-tag"
      },
      "env_file" => ".env.release",
      "ci" => {
        "command" => "bin/ci",
        "skip" => false
      },
      "assets" => {
        "command" => "bin/build-and-upload-assets",
        "env" => { "ASSET_VERSION" => "{{tag}}" }
      },
      "docker" => {
        "context" => ".",
        "extra_build_args" => [],
        "prepare_command" => nil,
        "prune_before_build" => true
      },
      "git" => {
        "push_branch" => true,
        "push_tag" => true,
        "remote" => "origin"
      },
      # deployer is required in .release.yml (docker | kamal) — no default
      "kamal" => {
        "destinations" => {
          "rc" => "staging",
          "production" => "production"
        },
        "sync_app_version" => true,
        "command" => "bundle exec kamal"
      }
    }.freeze

    class << self
      def load(root = nil)
        root ||= RepoRoot.detect
        path = File.join(root, ".release.yml")
        raw =
          if File.exist?(path)
            YAML.safe_load(File.read(path), permitted_classes: [], permitted_symbols: [], aliases: true) || {}
          else
            {}
          end
        raw = {} unless raw.is_a?(Hash)
        deep_merge(stringify_keys(DEFAULTS), stringify_keys(raw))
      end

      def stringify_keys(obj)
        case obj
        when Hash
          obj.to_h { |k, v| [ k.to_s, stringify_keys(v) ] }
        when Array
          obj.map { |e| stringify_keys(e) }
        else
          obj
        end
      end

      def deep_merge(base, override)
        base.merge(override) do |_key, old_val, new_val|
          if old_val.is_a?(Hash) && new_val.is_a?(Hash)
            deep_merge(old_val, new_val)
          else
            new_val
          end
        end
      end
    end
  end
end
