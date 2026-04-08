# frozen_string_literal: true

require "open3"

module GitDockerRelease
  module RepoRoot
    module_function

    def detect
      stdout, _stderr, status = Open3.capture3("git", "rev-parse", "--show-toplevel")
      return stdout.strip if status.success? && !stdout.strip.empty?

      Dir.pwd
    end
  end
end
