# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe GitDockerRelease::CiStepSummary do
  describe ".print" do
    it "prints totals and failed steps" do
      io = StringIO.new
      described_class.print(
        [
          { title: "Style: Ruby", success: true, duration_seconds: 2.1 },
          { title: "Tests: E2E", success: false, duration_seconds: 27.32 }
        ],
        io: io
      )

      out = io.string
      expect(out).to include("=== CI Step Summary ===")
      expect(out).to include("Steps: 2 total | 1 passed | 1 failed")
      expect(out).to include("Failed steps:")
      expect(out).to include("Tests: E2E (27.32s)")
    end

    it "omits failed section when all steps pass" do
      io = StringIO.new
      described_class.print([{ title: "Style: Ruby", success: true, duration_seconds: 1.0 }], io: io)
      out = io.string

      expect(out).to include("Steps: 1 total | 1 passed | 0 failed")
      expect(out).not_to include("Failed steps:")
    end
  end
end
