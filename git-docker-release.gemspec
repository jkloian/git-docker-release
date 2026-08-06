# frozen_string_literal: true

require_relative "lib/git_docker_release/version"

Gem::Specification.new do |spec|
  spec.name = "git-docker-release"
  spec.version = GitDockerRelease::VERSION
  spec.authors = [ "jkloian" ]
  spec.summary = "Interactive git tags and Docker or Kamal release pipeline for Rails-style repos"
  spec.description = "Enforces RC/production tagging semantics and runs either a local Docker image release or a Kamal deploy from a single release command."
  spec.homepage = "https://github.com/jkloian/git-docker-release"
  spec.license = "MIT"

  spec.required_ruby_version = ">= 3.2.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage

  spec.files = Dir.chdir(__dir__) do
    tracked = `git ls-files -z 2>/dev/null`.split("\x0")
    if tracked.empty?
      Dir["lib/**/*", "exe/*", "README.md", "*.gemspec"].flatten.select { |f| File.file?(f) }
    else
      tracked
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = [ "lib" ]

  spec.add_dependency "dotenv", ">= 2.8", "< 4"

  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.0"
end
