# frozen_string_literal: true

require "spec_helper"

RSpec.describe GitDockerRelease::DeployerResolver do
  def resolve(deployer)
    described_class.resolve!({ "deployer" => deployer })
  end

  it "resolves docker" do
    value = nil
    expect { value = resolve("docker") }.to output(/Release path: docker/).to_stdout
    expect(value).to eq("docker")
  end

  it "resolves kamal" do
    value = nil
    expect { value = resolve("kamal") }.to output(/Release path: kamal/).to_stdout
    expect(value).to eq("kamal")
  end

  it "strips whitespace" do
    value = nil
    expect { value = resolve("  kamal  ") }.to output(/Release path: kamal/).to_stdout
    expect(value).to eq("kamal")
  end

  it "fails fast when missing" do
    expect { resolve(nil) }.to raise_error(GitDockerRelease::Error, /Set deployer: docker or deployer: kamal/)
    expect { resolve("") }.to raise_error(GitDockerRelease::Error, /Set deployer: docker or deployer: kamal/)
  end

  it "fails fast when invalid" do
    expect { resolve("heroku") }.to raise_error(GitDockerRelease::Error, /Invalid deployer: "heroku"/)
  end
end
