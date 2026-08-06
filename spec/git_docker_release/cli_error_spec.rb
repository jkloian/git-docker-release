# frozen_string_literal: true

require "spec_helper"
require "open3"

RSpec.describe "CLI Error formatting" do
  it "prints Error: message without a backtrace for policy failures" do
    exe = File.expand_path("../../exe/git-docker-release", __dir__)
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, ".release.yml"), "branches:\n  rc: staging\n")
      stdout, stderr, status = Open3.capture3(
        { "BUNDLE_GEMFILE" => File.expand_path("../../Gemfile", __dir__) },
        "bundle", "exec", "ruby", "-I", File.expand_path("../../lib", __dir__), exe, "release",
        chdir: dir
      )

      expect(status.exitstatus).to eq(1)
      expect(stderr).to match(/\AError: Set deployer: docker or deployer: kamal in \.release\.yml\n\z/)
      expect(stderr).not_to match(/from |backtrace|Error\.rb|deployer_resolver/i)
      expect(stdout).to eq("")
    end
  end
end
