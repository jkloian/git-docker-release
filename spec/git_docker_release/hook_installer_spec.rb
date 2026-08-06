# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "fileutils"

RSpec.describe GitDockerRelease::HookInstaller do
  it "installs executable pre-connect hook" do
    Dir.mktmpdir do |dir|
      path = nil
      expect { path = described_class.install!(root: dir) }.to output(/Installed/).to_stdout
      expect(path).to end_with(".kamal/hooks/pre-connect")
      expect(File.executable?(path)).to eq(true)
      body = File.read(path)
      expect(body).to include(described_class::MARKER)
      expect(body).to include("git-docker-release kamal-guard")
      expect(body).to include("only for `kamal deploy`")
    end
  end

  it "reinstalls gem-managed hook" do
    Dir.mktmpdir do |dir|
      expect { described_class.install!(root: dir) }.to output(/Installed/).to_stdout
      path = nil
      expect { path = described_class.install!(root: dir) }.to output(/Installed/).to_stdout
      expect(File.read(path)).to include(described_class::MARKER)
    end
  end

  it "refuses to overwrite custom hook without --force" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, described_class::HOOK_REL)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "#!/bin/sh\necho custom\n")
      expect {
        described_class.install!(root: dir)
      }.to raise_error(GitDockerRelease::Error, /Refusing to overwrite custom/)
    end
  end

  it "overwrites custom hook with force" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, described_class::HOOK_REL)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "#!/bin/sh\necho custom\n")
      expect { described_class.install!(root: dir, force: true) }.to output(/Installed/).to_stdout
      expect(File.read(path)).to include(described_class::MARKER)
    end
  end
end
