# frozen_string_literal: true

module GitDockerRelease
  module CiStepSummary
    module_function

    def print(step_results, io: $stdout)
      results = Array(step_results)
      total = results.length
      passed = results.count { |result| result[:success] }
      failed = total - passed

      io.puts
      io.puts "=== CI Step Summary ==="
      io.puts "Steps: #{total} total | #{passed} passed | #{failed} failed"

      return if failed.zero?

      io.puts "Failed steps:"
      results.each do |result|
        next if result[:success]

        io.puts "  - #{result[:title]} (#{format_duration(result[:duration_seconds])})"
      end
    end

    def format_duration(duration_seconds)
      format("%.2fs", duration_seconds.to_f)
    end
  end
end
