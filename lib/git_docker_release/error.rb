# frozen_string_literal: true

module GitDockerRelease
  # Expected policy / guard / user-facing failures. Caught by the CLI for clean output.
  class Error < StandardError; end
end
