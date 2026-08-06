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
      expect(cfg["deployer"]).to be_nil
      expect(cfg.dig("kamal", "destinations", "rc")).to eq("staging")
      expect(cfg.dig("kamal", "sync_app_version")).to eq(true)
      expect(cfg.dig("kamal", "command")).to eq("bundle exec kamal")
    end
  end

  it "merges kamal settings from user yaml" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, ".release.yml"), <<~YAML)
        deployer: kamal
        kamal:
          destinations:
            rc: preview
          sync_app_version: false
      YAML

      cfg = described_class.load(dir)
      expect(cfg["deployer"]).to eq("kamal")
      expect(cfg.dig("kamal", "destinations", "rc")).to eq("preview")
      expect(cfg.dig("kamal", "destinations", "production")).to eq("production")
      expect(cfg.dig("kamal", "sync_app_version")).to eq(false)
    end
  end
end
