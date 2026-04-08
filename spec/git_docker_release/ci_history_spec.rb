# frozen_string_literal: true

require "spec_helper"
require "tempfile"
require "json"
require "open3"
require "stringio"

RSpec.describe GitDockerRelease::CiHistory do
  around do |example|
    Tempfile.create("ci_history") do |temp|
      ENV["CI_HISTORY_PATH"] = temp.path
      File.write(temp.path, "[]")
      example.run
      ENV.delete("CI_HISTORY_PATH")
    end
  end

  describe ".append_run!" do
    it "stores a run record" do
      allow(described_class).to receive(:git_output).with("git", "branch", "--show-current").and_return("staging")
      allow(described_class).to receive(:git_output).with("git", "rev-parse", "HEAD").and_return("abc123")

      run = described_class.append_run!(status: "success", duration_seconds: 12)

      expect(run["status"]).to eq("success")
      expect(run["duration"]).to eq(12)
      expect(run["branch"]).to eq("staging")
      expect(run["commit_hash"]).to eq("abc123")
      expect(JSON.parse(File.read(ENV.fetch("CI_HISTORY_PATH"))).length).to eq(1)
    end

    it "trims history to max entries" do
      allow(described_class).to receive(:git_output).with("git", "branch", "--show-current").and_return("staging")
      allow(described_class).to receive(:git_output).with("git", "rev-parse", "HEAD").and_return("abc123")

      205.times { described_class.append_run!(status: "success", duration_seconds: 1) }

      history = JSON.parse(File.read(ENV.fetch("CI_HISTORY_PATH")))
      expect(history.length).to eq(200)
    end
  end

  describe ".last_successful_commit_for_branch" do
    it "returns latest success for a given branch" do
      File.write(
        ENV.fetch("CI_HISTORY_PATH"),
        JSON.generate(
          [
            { "branch" => "staging", "commit_hash" => "111", "status" => "success" },
            { "branch" => "master", "commit_hash" => "222", "status" => "fail" },
            { "branch" => "staging", "commit_hash" => "333", "status" => "success" }
          ]
        )
      )

      expect(described_class.last_successful_commit_for_branch("staging")).to eq("333")
      expect(described_class.last_successful_commit_for_branch("master")).to be_nil
    end
  end

  describe ".read_history" do
    it "handles invalid json safely" do
      File.write(ENV.fetch("CI_HISTORY_PATH"), "{bad json")
      expect(described_class.read_history).to eq([])
    end

    it "returns empty array when history content is not an array" do
      File.write(ENV.fetch("CI_HISTORY_PATH"), JSON.generate({ "foo" => "bar" }))
      expect(described_class.read_history).to eq([])
    end
  end

  describe ".history_path" do
    it "uses default path under repo root when CI_HISTORY_PATH is empty" do
      ENV["CI_HISTORY_PATH"] = ""
      allow(GitDockerRelease::RepoRoot).to receive(:detect).and_return("/tmp/myrepo")

      expect(described_class.history_path).to eq("/tmp/myrepo/.ci_history.json")
    end
  end

  describe ".print_last" do
    it "prints a message when no runs are recorded" do
      File.write(ENV.fetch("CI_HISTORY_PATH"), "[]")
      expect { described_class.print_last(5) }.to output(/No CI runs recorded yet/).to_stdout
    end

    it "prints most recent runs in reverse order" do
      File.write(
        ENV.fetch("CI_HISTORY_PATH"),
        JSON.generate(
          [
            { "timestamp" => "2026-01-01T00:00:00Z", "branch" => "staging", "commit_hash" => "aaa", "status" => "success", "duration" => 10 },
            { "timestamp" => "2026-01-01T01:00:00Z", "branch" => "master", "commit_hash" => "bbb", "status" => "fail", "duration" => 20 }
          ]
        )
      )

      output = capture_stdout { described_class.print_last(5) }
      expect(output).to include("Last 2 CI runs:")
      expect(output).to include("2026-01-01T01:00:00Z | master | bbb | fail | 20s")
      expect(output).to include("2026-01-01T00:00:00Z | staging | aaa | success | 10s")
    end
  end

  describe ".git_output" do
    it "returns unknown when command fails" do
      status = instance_double(Process::Status, success?: false)
      allow(Open3).to receive(:capture3).with("git", "status").and_return([ "", "error", status ])

      expect(described_class.git_output("git", "status")).to eq("unknown")
    end
  end

  def capture_stdout
    original_stdout = $stdout
    fake = StringIO.new
    $stdout = fake
    yield
    fake.string
  ensure
    $stdout = original_stdout
  end
end
