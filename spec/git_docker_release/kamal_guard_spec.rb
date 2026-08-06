# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe GitDockerRelease::KamalGuard do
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
    File.write(File.join(dir, ".release.yml"), <<~YAML)
      deployer: kamal
      branches:
        rc: staging
        production: master
    YAML
  end

  def with_env(vars)
    originals = vars.keys.to_h { |k| [ k, ENV[k] ] }
    vars.each do |key, value|
      if value.nil?
        ENV.delete(key)
      else
        ENV[key] = value
      end
    end
    yield
  ensure
    originals.each do |key, value|
      if value.nil?
        ENV.delete(key)
      else
        ENV[key] = value
      end
    end
  end

  it "skips when KAMAL_COMMAND is not deploy" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "feature", tags: [])
      with_env("KAMAL_COMMAND" => "app", "KAMAL_DESTINATION" => "production") do
        result = nil
        expect {
          result = described_class.run!(root: dir)
        }.to output(/kamal-guard: skip.*only enforce deploy/).to_stdout
        expect(result).to be_nil
      end
    end
  end

  it "skips when KAMAL_COMMAND is unset" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "feature", tags: [])
      with_env("KAMAL_COMMAND" => nil, "KAMAL_DESTINATION" => "staging") do
        result = nil
        expect {
          result = described_class.run!(root: dir)
        }.to output(/kamal-guard: skip/).to_stdout
        expect(result).to be_nil
      end
    end
  end

  it "requires KAMAL_DESTINATION for deploy" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "staging", tags: [ "v1.0.0rc1" ])
      with_env("KAMAL_COMMAND" => "deploy", "KAMAL_DESTINATION" => nil) do
        expect { described_class.run!(root: dir) }.to raise_error(GitDockerRelease::Error, /KAMAL_DESTINATION is unset/)
      end
    end
  end

  it "passes when destination matches branch on deploy" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "staging", tags: [ "v1.0.0rc1" ])
      with_env("KAMAL_COMMAND" => "deploy", "KAMAL_DESTINATION" => "staging") do
        result = nil
        expect { result = described_class.run!(root: dir) }.to output(/kamal-guard ok/).to_stdout
        expect(result.tag).to eq("v1.0.0rc1")
      end
    end
  end

  it "fails when destination mismatches branch on deploy" do
    Dir.mktmpdir do |dir|
      init_repo(dir, branch: "staging", tags: [ "v1.0.0rc1" ])
      with_env("KAMAL_COMMAND" => "deploy", "KAMAL_DESTINATION" => "production") do
        expect { described_class.run!(root: dir) }.to raise_error(GitDockerRelease::Error, /does not match branch/)
      end
    end
  end
end
