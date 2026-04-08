# frozen_string_literal: true

require "git_docker_release"

RSpec.configure do |config|
  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
end
