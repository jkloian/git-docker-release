# frozen_string_literal: true

require "json"
require "open3"
require "time"
require_relative "repo_root"

module GitDockerRelease
  module CiHistory
    MAX_ENTRIES = 200
    module_function

    def print_last(limit = 5)
      runs = read_history.last(limit)
      if runs.empty?
        puts "No CI runs recorded yet."
        return
      end

      puts "Last #{runs.length} CI runs:"
      runs.reverse_each do |run|
        puts [
          run["timestamp"],
          run["branch"],
          run["commit_hash"],
          run["status"],
          "#{run["duration"]}s"
        ].join(" | ")
      end
    end

    def append_run!(status:, duration_seconds:)
      run = {
        "timestamp" => Time.now.utc.iso8601,
        "branch" => git_output("git", "branch", "--show-current"),
        "commit_hash" => git_output("git", "rev-parse", "HEAD"),
        "status" => status,
        "duration" => duration_seconds.to_i
      }

      history = read_history
      history << run
      history = history.last(MAX_ENTRIES)
      write_history(history)
      run
    end

    def last_successful_commit_for_branch(branch)
      read_history.reverse_each do |run|
        next unless run["status"] == "success"
        next unless run["branch"] == branch

        return run["commit_hash"]
      end
      nil
    end

    def history_path
      env_path = ENV["CI_HISTORY_PATH"]
      return env_path unless env_path.nil? || env_path.empty?

      File.join(RepoRoot.detect, ".ci_history.json")
    end

    def read_history
      return [] unless File.exist?(history_path)

      parsed = JSON.parse(File.read(history_path))
      parsed.is_a?(Array) ? parsed : []
    rescue JSON::ParserError
      []
    end

    def write_history(history)
      File.write(history_path, JSON.pretty_generate(history))
    end

    def git_output(*command)
      stdout, _stderr, status = Open3.capture3(*command)
      return stdout.strip if status.success?

      "unknown"
    end
  end
end
