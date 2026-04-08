# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe GitDockerRelease::Config do
  it "merges user yaml over defaults" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, ".release.yml"), <<~YAML)
        ci:
          skip: true
        branches:
          rc: develop
      YAML

      cfg = described_class.load(dir)
      expect(cfg.dig("ci", "skip")).to eq(true)
      expect(cfg.dig("ci", "command")).to eq("bin/ci")
      expect(cfg.dig("branches", "rc")).to eq("develop")
      expect(cfg.dig("branches", "production")).to eq("master")
    end
  end

  it "returns defaults when file missing" do
    Dir.mktmpdir do |dir|
      cfg = described_class.load(dir)
      expect(cfg.dig("branches", "rc")).to eq("staging")
      expect(cfg.dig("docker", "prune_before_build")).to eq(true)
    end
  end
end
