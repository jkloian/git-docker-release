# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "fileutils"
require "open3"

RSpec.describe GitDockerRelease::DeployGuard do
  def init_repo(dir, branch:, tags: [])
    Dir.chdir(dir) do
      system("git", "init", "-q", out: File::NULL, err: File::NULL)
      system("git", "config", "user.email", "test@example.com", out: File::NULL, err: File::NULL)
      system("git", "config", "user.name", "Test", out: File::NULL, err: File::NULL)
      File.write("README", "x")
      system("git", "add", "README", out: File::NULL, err: File::NULL)
      system("git", "commit", "-qm", "init", out: File::NULL, err: File::NULL)
      system("git", "branch", "-M", branch, out: File::NULL, err: File::NULL)
      tags.each do |tag|
        system("git", "tag", tag, out: File::NULL, err: File::NULL)
      end
    end
  end

  def write_release_yml(dir, extra = "")
    File.write(File.join(dir, ".release.yml"), <<~YAML)
      deployer: docker
      branches:
        rc: staging
        production: master
      #{extra}
    YAML
  end

  it "accepts RC tag on staging and maps destination" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "staging", tags: [ "v1.2.3rc1" ])
      write_release_yml(dir)
      result = described_class.verify!(root: dir)
      expect(result.branch).to eq("staging")
      expect(result.tag).to eq("v1.2.3rc1")
      expect(result.destination).to eq("staging")
      expect(result.release_kind).to eq(:rc)
    end
  end

  it "accepts production tag on master" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "master", tags: [ "v1.2.3" ])
      write_release_yml(dir)
      result = described_class.verify!(root: dir)
      expect(result.tag).to eq("v1.2.3")
      expect(result.destination).to eq("production")
      expect(result.release_kind).to eq(:production)
    end
  end

  it "rejects wrong branch" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "feature", tags: [ "v1.0.0" ])
      write_release_yml(dir)
      expect { described_class.verify!(root: dir) }.to raise_error(GitDockerRelease::Error, /only run from staging or master/)
    end
  end

  it "rejects missing matching tag" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "staging", tags: [ "v1.0.0" ])
      write_release_yml(dir)
      expect { described_class.verify!(root: dir) }.to raise_error(GitDockerRelease::Error, /No valid release tag/)
    end
  end

  it "rejects destination mismatch" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "staging", tags: [ "v1.2.3rc1" ])
      write_release_yml(dir)
      expect {
        described_class.verify!(root: dir, destination: "production")
      }.to raise_error(GitDockerRelease::Error, /does not match branch "staging"/)
    end
  end

  it "accepts matching explicit destination" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "staging", tags: [ "v1.2.3rc1" ])
      write_release_yml(dir)
      result = described_class.verify!(root: dir, destination: "staging")
      expect(result.destination).to eq("staging")
    end
  end

  it "uses kamal destination overrides from config" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "staging", tags: [ "v1.0.0rc1" ])
      write_release_yml(dir, <<~YAML)
        kamal:
          destinations:
            rc: preview
      YAML
      result = described_class.verify!(root: dir)
      expect(result.destination).to eq("preview")
    end
  end
end
