# frozen_string_literal: true

require "fileutils"
require_relative "error"
require_relative "repo_root"

module GitDockerRelease
  class HookInstaller
    MARKER = "git-docker-release Kamal guard"
    HOOK_REL = File.join(".kamal", "hooks", "pre-connect")

    HOOK_BODY = <<~BASH
      #!/usr/bin/env bash
      set -euo pipefail
      # #{MARKER} — do not edit; regenerate via:
      #   bundle exec git-docker-release install-hooks
      # Enforces branch/tag/destination only for `kamal deploy` (see kamal-guard).
      bundle exec git-docker-release kamal-guard
    BASH

    def self.install!(root: nil, force: false)
      new(root: root).install!(force: force)
    end

    def initialize(root: nil)
      @root = File.expand_path(root || RepoRoot.detect)
    end

    def install!(force: false)
      path = File.join(@root, HOOK_REL)
      FileUtils.mkdir_p(File.dirname(path))

      if File.exist?(path) && !force
        existing = File.read(path)
        unless existing.include?(MARKER)
          raise Error, "Refusing to overwrite custom #{HOOK_REL} (missing gem marker). Re-run with --force to replace."
        end
      end

      File.write(path, HOOK_BODY)
      File.chmod(0o755, path)
      puts "Installed #{HOOK_REL}"
      path
    end
  end
end
