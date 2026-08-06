# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "fileutils"

RSpec.describe GitDockerRelease::KamalReleaseRunner do
  def init_repo(dir, branch:, tags: [])
    Dir.chdir(dir) do
      system("git", "init", "-q", out: File::NULL, err: File::NULL)
      system("git", "config", "user.email", "test@example.com", out: File::NULL, err: File::NULL)
      system("git", "config", "user.name", "Test", out: File::NULL, err: File::NULL)
      File.write("README", "x")
      system("git", "add", "README", out: File::NULL, err: File::NULL)
      system("git", "commit", "-qm", "init", out: File::NULL, err: File::NULL)
      system("git", "branch", "-M", branch, out: File::NULL, err: File::NULL)
      tags.each { |tag| system("git", "tag", tag, out: File::NULL, err: File::NULL) }
    end
  end

  it "syncs APP_VERSION and invokes kamal deploy with --version" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "staging", tags: [ "v2.0.0rc1" ])
      File.write(File.join(dir, ".release.yml"), <<~YAML)
        deployer: kamal
        ci:
          skip: true
        git:
          push_branch: false
          push_tag: false
        kamal:
          command: echo kamal
          sync_app_version: true
      YAML
      FileUtils.mkdir_p(File.join(dir, "config"))
      File.write(File.join(dir, "config", "deploy.staging.yml"), <<~YAML)
        env:
          clear:
            APP_VERSION: v1.0.0rc1
      YAML

      commands = []
      runner = described_class.new(root: dir)
      runner.define_singleton_method(:run_cmd!) do |command, env: {}, allow_failure: false|
        commands << command
      end

      expect { runner.run! }.to output(/Kamal release completed/).to_stdout
      expect(File.read(File.join(dir, "config", "deploy.staging.yml"))).to include("APP_VERSION: v2.0.0rc1")
      expect(commands.any? { |c| c.include?("deploy -d staging") && c.include?("--version v2.0.0rc1") }).to eq(true)
    end
  end
end
