# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "fileutils"

RSpec.describe GitDockerRelease::AppVersionSync do
  def write_deploy(dir, destination, app_version)
    config_dir = File.join(dir, "config")
    FileUtils.mkdir_p(config_dir)
    path = File.join(config_dir, "deploy.#{destination}.yml")
    File.write(path, <<~YAML)
      # Staging destination
      servers:
        web:
          hosts:
            - example
      env:
        clear:
          APP_VERSION: #{app_version}
          OTEL_SERVICE_NAME: demo
    YAML
    path
  end

  it "updates all APP_VERSION lines when builder args also define it" do
    Dir.mktmpdir do |dir|
      config_dir = File.join(dir, "config")
      FileUtils.mkdir_p(config_dir)
      path = File.join(config_dir, "deploy.staging.yml")
      File.write(path, <<~YAML)
        builder:
          args:
            APP_VERSION: v1.0.0rc1
        env:
          clear:
            APP_VERSION: v1.0.0rc1
      YAML
      described_class.sync!(root: dir, destination: "staging", tag: "v1.0.0rc2")
      content = File.read(path)
      expect(content.scan(/APP_VERSION: v1\.0\.0rc2/).size).to eq(2)
    end
  end

  it "updates APP_VERSION when different" do
    Dir.mktmpdir do |dir|
      path = write_deploy(dir, "staging", "v1.0.0rc1")
      changed = nil
      expect {
        changed = described_class.sync!(root: dir, destination: "staging", tag: "v1.0.0rc2")
      }.to output(/Updated APP_VERSION to v1.0.0rc2/).to_stdout
      expect(changed).to eq(true)
      content = File.read(path)
      expect(content).to include("APP_VERSION: v1.0.0rc2")
      expect(content).to include("# Staging destination")
      expect(content).to include("OTEL_SERVICE_NAME: demo")
    end
  end

  it "returns false when already in sync" do
    Dir.mktmpdir do |dir|
      write_deploy(dir, "staging", "v1.0.0rc2")
      changed = described_class.sync!(root: dir, destination: "staging", tag: "v1.0.0rc2")
      expect(changed).to eq(false)
    end
  end

  it "fails when file missing" do
    Dir.mktmpdir do |dir|
      expect {
        described_class.sync!(root: dir, destination: "staging", tag: "v1.0.0")
      }.to raise_error(GitDockerRelease::Error, /Missing .*deploy\.staging\.yml/)
    end
  end

  it "fails when APP_VERSION key missing" do
    Dir.mktmpdir do |dir|
      config_dir = File.join(dir, "config")
      FileUtils.mkdir_p(config_dir)
      File.write(File.join(config_dir, "deploy.staging.yml"), "servers: {}\n")
      expect {
        described_class.sync!(root: dir, destination: "staging", tag: "v1.0.0")
      }.to raise_error(GitDockerRelease::Error, /Set env\.clear\.APP_VERSION/)
    end
  end
end
