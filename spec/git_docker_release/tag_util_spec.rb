# frozen_string_literal: true

require "spec_helper"
require "open3"

RSpec.describe GitDockerRelease::TagUtil do
  describe ".parse_tag" do
    context "with production tags" do
      it "parses a valid production tag" do
        result = described_class.parse_tag("v1.2.3")
        expect(result).to eq({
          type: :production,
          major: 1,
          minor: 2,
          patch: 3,
          rc: nil,
          full: "v1.2.3"
        })
      end

      it "parses a production tag with double digits" do
        result = described_class.parse_tag("v10.20.30")
        expect(result).to eq({
          type: :production,
          major: 10,
          minor: 20,
          patch: 30,
          rc: nil,
          full: "v10.20.30"
        })
      end
    end

    context "with RC tags" do
      it "parses a valid RC tag" do
        result = described_class.parse_tag("v1.2.3rc4")
        expect(result).to eq({
          type: :rc,
          major: 1,
          minor: 2,
          patch: 3,
          rc: 4,
          full: "v1.2.3rc4"
        })
      end

      it "parses an RC tag with double digits" do
        result = described_class.parse_tag("v10.20.30rc15")
        expect(result).to eq({
          type: :rc,
          major: 10,
          minor: 20,
          patch: 30,
          rc: 15,
          full: "v10.20.30rc15"
        })
      end
    end

    context "with invalid tags" do
      it "returns nil for tags without version prefix" do
        expect(described_class.parse_tag("1.2.3")).to be_nil
      end

      it "returns nil for tags with invalid format" do
        expect(described_class.parse_tag("v1.2")).to be_nil
        expect(described_class.parse_tag("v1.2.3.4")).to be_nil
        expect(described_class.parse_tag("version1.2.3")).to be_nil
      end

      it "returns nil for nil input" do
        expect(described_class.parse_tag(nil)).to be_nil
      end

      it "returns nil for empty string" do
        expect(described_class.parse_tag("")).to be_nil
      end
    end
  end

  describe ".get_all_tags" do
    it "returns an array of tags from git" do
      allow(Open3).to receive(:capture3).with("git", "tag", "--sort=-version:refname")
        .and_return([ "v1.2.0\nv1.1.0\nv1.0.0\n", "", double(success?: true) ])

      tags = described_class.get_all_tags
      expect(tags).to eq([ "v1.2.0", "v1.1.0", "v1.0.0" ])
    end

    it "returns empty array when git command fails" do
      allow(Open3).to receive(:capture3).with("git", "tag", "--sort=-version:refname")
        .and_return([ "", "error", double(success?: false) ])

      tags = described_class.get_all_tags
      expect(tags).to eq([])
    end

    it "handles empty tag list" do
      allow(Open3).to receive(:capture3).with("git", "tag", "--sort=-version:refname")
        .and_return([ "", "", double(success?: true) ])

      tags = described_class.get_all_tags
      expect(tags).to eq([])
    end

    it "strips whitespace from tags" do
      allow(Open3).to receive(:capture3).with("git", "tag", "--sort=-version:refname")
        .and_return([ "  v1.2.0  \n  v1.1.0  \n", "", double(success?: true) ])

      tags = described_class.get_all_tags
      expect(tags).to eq([ "v1.2.0", "v1.1.0" ])
    end
  end

  describe ".parse_all_tags" do
    it "categorizes tags correctly" do
      allow(described_class).to receive(:get_all_tags).and_return([ "v1.2.0", "v1.1.0rc1", "v1.0.0" ])

      result = described_class.parse_all_tags

      expect(result[:all].keys).to contain_exactly("v1.2.0", "v1.1.0rc1", "v1.0.0")
      expect(result[:production].keys).to contain_exactly("v1.2.0", "v1.0.0")
      expect(result[:rc].keys).to contain_exactly("v1.1.0rc1")
    end

    it "filters out invalid tags" do
      allow(described_class).to receive(:get_all_tags).and_return([ "v1.2.0", "invalid", "v1.0.0" ])

      result = described_class.parse_all_tags

      expect(result[:all].keys).to contain_exactly("v1.2.0", "v1.0.0")
      expect(result[:all].keys).not_to include("invalid")
    end

    it "handles empty tag list" do
      allow(described_class).to receive(:get_all_tags).and_return([])

      result = described_class.parse_all_tags

      expect(result[:all]).to be_empty
      expect(result[:production]).to be_empty
      expect(result[:rc]).to be_empty
    end
  end

  describe ".find_latest_rc_for_version" do
    it "finds the latest RC for a specific version" do
      rc_tags = {
        "v1.2.0rc1" => { type: :rc, major: 1, minor: 2, patch: 0, rc: 1, full: "v1.2.0rc1" },
        "v1.2.0rc5" => { type: :rc, major: 1, minor: 2, patch: 0, rc: 5, full: "v1.2.0rc5" },
        "v1.2.0rc3" => { type: :rc, major: 1, minor: 2, patch: 0, rc: 3, full: "v1.2.0rc3" },
        "v1.3.0rc1" => { type: :rc, major: 1, minor: 3, patch: 0, rc: 1, full: "v1.3.0rc1" }
      }

      result = described_class.find_latest_rc_for_version(1, 2, 0, rc_tags)
      expect(result[0]).to eq("v1.2.0rc5")
      expect(result[1][:rc]).to eq(5)
    end

    it "returns nil when no RC exists for version" do
      rc_tags = {
        "v1.3.0rc1" => { type: :rc, major: 1, minor: 3, patch: 0, rc: 1, full: "v1.3.0rc1" }
      }

      result = described_class.find_latest_rc_for_version(1, 2, 0, rc_tags)
      expect(result).to be_nil
    end

    it "returns nil when rc_tags is empty" do
      result = described_class.find_latest_rc_for_version(1, 2, 0, {})
      expect(result).to be_nil
    end
  end

  describe ".find_latest_production" do
    it "finds the latest production tag by version" do
      production_tags = {
        "v1.2.0" => { type: :production, major: 1, minor: 2, patch: 0, rc: nil, full: "v1.2.0" },
        "v1.1.0" => { type: :production, major: 1, minor: 1, patch: 0, rc: nil, full: "v1.1.0" },
        "v1.0.0" => { type: :production, major: 1, minor: 0, patch: 0, rc: nil, full: "v1.0.0" }
      }

      result = described_class.find_latest_production(production_tags)
      expect(result[0]).to eq("v1.2.0")
    end

    it "handles major version differences" do
      production_tags = {
        "v2.0.0" => { type: :production, major: 2, minor: 0, patch: 0, rc: nil, full: "v2.0.0" },
        "v1.9.9" => { type: :production, major: 1, minor: 9, patch: 9, rc: nil, full: "v1.9.9" }
      }

      result = described_class.find_latest_production(production_tags)
      expect(result[0]).to eq("v2.0.0")
    end

    it "returns nil when production_tags is empty" do
      result = described_class.find_latest_production({})
      expect(result).to be_nil
    end
  end

  describe ".suggest_next_rc" do
    context "when RC tags exist" do
      it "suggests incrementing the latest RC tag" do
        tags_data = {
          all: {},
          rc: {
            "v1.3.0rc14" => { type: :rc, major: 1, minor: 3, patch: 0, rc: 14, full: "v1.3.0rc14" }
          },
          production: {}
        }

        result = described_class.suggest_next_rc(tags_data)
        expect(result).to eq("v1.3.0rc15")
      end

      it "suggests incrementing the latest RC even with multiple versions" do
        tags_data = {
          all: {},
          rc: {
            "v1.3.0rc14" => { type: :rc, major: 1, minor: 3, patch: 0, rc: 14, full: "v1.3.0rc14" },
            "v1.4.0rc1" => { type: :rc, major: 1, minor: 4, patch: 0, rc: 1, full: "v1.4.0rc1" }
          },
          production: {}
        }

        result = described_class.suggest_next_rc(tags_data)
        expect(result).to eq("v1.4.0rc2")
      end
    end

    context "when only production tags exist" do
      it "suggests next patch RC from latest production" do
        tags_data = {
          all: {},
          rc: {},
          production: {
            "v1.4.0" => { type: :production, major: 1, minor: 4, patch: 0, rc: nil, full: "v1.4.0" }
          }
        }

        result = described_class.suggest_next_rc(tags_data)
        expect(result).to eq("v1.4.1rc1")
      end
    end

    context "when both RC and production tags exist" do
      it "suggests based on production when production is newer (bug fix)" do
        tags_data = {
          all: {},
          rc: {
            "v1.4.0rc10" => { type: :rc, major: 1, minor: 4, patch: 0, rc: 10, full: "v1.4.0rc10" }
          },
          production: {
            "v1.5.0" => { type: :production, major: 1, minor: 5, patch: 0, rc: nil, full: "v1.5.0" }
          }
        }

        result = described_class.suggest_next_rc(tags_data)
        expect(result).to eq("v1.5.1rc1")
      end

      it "suggests incrementing RC when RC version is newer than production" do
        tags_data = {
          all: {},
          rc: {
            "v1.5.0rc3" => { type: :rc, major: 1, minor: 5, patch: 0, rc: 3, full: "v1.5.0rc3" }
          },
          production: {
            "v1.4.0" => { type: :production, major: 1, minor: 4, patch: 0, rc: nil, full: "v1.4.0" }
          }
        }

        result = described_class.suggest_next_rc(tags_data)
        expect(result).to eq("v1.5.0rc4")
      end

      it "suggests incrementing RC when versions are equal" do
        tags_data = {
          all: {},
          rc: {
            "v1.5.0rc3" => { type: :rc, major: 1, minor: 5, patch: 0, rc: 3, full: "v1.5.0rc3" }
          },
          production: {
            "v1.5.0" => { type: :production, major: 1, minor: 5, patch: 0, rc: nil, full: "v1.5.0" }
          }
        }

        result = described_class.suggest_next_rc(tags_data)
        expect(result).to eq("v1.5.0rc4")
      end

      it "handles patch version differences correctly" do
        tags_data = {
          all: {},
          rc: {
            "v1.5.0rc5" => { type: :rc, major: 1, minor: 5, patch: 0, rc: 5, full: "v1.5.0rc5" }
          },
          production: {
            "v1.5.1" => { type: :production, major: 1, minor: 5, patch: 1, rc: nil, full: "v1.5.1" }
          }
        }

        result = described_class.suggest_next_rc(tags_data)
        expect(result).to eq("v1.5.2rc1")
      end

      it "handles major version differences correctly" do
        tags_data = {
          all: {},
          rc: {
            "v1.9.9rc10" => { type: :rc, major: 1, minor: 9, patch: 9, rc: 10, full: "v1.9.9rc10" }
          },
          production: {
            "v2.0.0" => { type: :production, major: 2, minor: 0, patch: 0, rc: nil, full: "v2.0.0" }
          }
        }

        result = described_class.suggest_next_rc(tags_data)
        expect(result).to eq("v2.0.1rc1")
      end
    end

    context "when no tags exist" do
      it "suggests first RC tag" do
        tags_data = {
          all: {},
          rc: {},
          production: {}
        }

        result = described_class.suggest_next_rc(tags_data)
        expect(result).to eq("v1.0.0rc1")
      end
    end
  end

  describe ".suggest_production_bumps" do
    it "suggests patch, minor, and major bumps" do
      latest_prod_tag = "v1.4.0"
      latest_prod_parsed = { type: :production, major: 1, minor: 4, patch: 0, rc: nil, full: "v1.4.0" }

      result = described_class.suggest_production_bumps(latest_prod_tag, latest_prod_parsed)

      expect(result[:patch]).to eq("v1.4.1")
      expect(result[:minor]).to eq("v1.5.0")
      expect(result[:major]).to eq("v2.0.0")
    end

    it "handles version with double digits" do
      latest_prod_tag = "v10.20.30"
      latest_prod_parsed = { type: :production, major: 10, minor: 20, patch: 30, rc: nil, full: "v10.20.30" }

      result = described_class.suggest_production_bumps(latest_prod_tag, latest_prod_parsed)

      expect(result[:patch]).to eq("v10.20.31")
      expect(result[:minor]).to eq("v10.21.0")
      expect(result[:major]).to eq("v11.0.0")
    end
  end

  describe ".get_current_branch" do
    it "returns the current branch name" do
      allow(Open3).to receive(:capture3).with("git", "branch", "--show-current")
        .and_return([ "staging\n", "", double(success?: true) ])

      result = described_class.get_current_branch
      expect(result).to eq("staging")
    end

    it "returns nil when git command fails" do
      allow(Open3).to receive(:capture3).with("git", "branch", "--show-current")
        .and_return([ "", "error", double(success?: false) ])

      result = described_class.get_current_branch
      expect(result).to be_nil
    end

    it "strips whitespace from branch name" do
      allow(Open3).to receive(:capture3).with("git", "branch", "--show-current")
        .and_return([ "  master  \n", "", double(success?: true) ])

      result = described_class.get_current_branch
      expect(result).to eq("master")
    end
  end

  describe ".validate_branch_for_tag" do
    context "with RC tags" do
      it "returns valid when on staging branch" do
        result = described_class.validate_branch_for_tag("staging", :rc)
        expect(result[:valid]).to be true
        expect(result[:warning]).to be_nil
      end

      it "returns warning when not on staging branch" do
        result = described_class.validate_branch_for_tag("master", :rc)
        expect(result[:valid]).to be false
        expect(result[:warning]).to include("WARNING")
        expect(result[:warning]).to include("staging")
        expect(result[:warning]).to include("master")
      end

      it "returns warning when on feature branch" do
        result = described_class.validate_branch_for_tag("feature/test", :rc)
        expect(result[:valid]).to be false
        expect(result[:warning]).to include("feature/test")
      end

      it "respects custom rc_branch name" do
        result = described_class.validate_branch_for_tag("develop", :rc, rc_branch: "develop", production_branch: "main")
        expect(result[:valid]).to be true
      end
    end

    context "with production tags" do
      it "returns valid when on master branch" do
        result = described_class.validate_branch_for_tag("master", :production)
        expect(result[:valid]).to be true
        expect(result[:warning]).to be_nil
      end

      it "returns warning when not on master branch" do
        result = described_class.validate_branch_for_tag("staging", :production)
        expect(result[:valid]).to be false
        expect(result[:warning]).to include("WARNING")
        expect(result[:warning]).to include("master")
        expect(result[:warning]).to include("staging")
      end

      it "returns warning when on feature branch" do
        result = described_class.validate_branch_for_tag("feature/test", :production)
        expect(result[:valid]).to be false
        expect(result[:warning]).to include("feature/test")
      end
    end
  end

  describe ".create_tag" do
    it "creates a tag successfully" do
      allow(Open3).to receive(:capture3).with("git", "tag", "v1.2.3")
        .and_return([ "", "", double(success?: true) ])

      success, error = described_class.create_tag("v1.2.3")
      expect(success).to be true
      expect(error).to be_empty
    end

    it "creates a tag with message" do
      allow(Open3).to receive(:capture3).with("git", "tag", "v1.2.3", "-m", "Release v1.2.3")
        .and_return([ "", "", double(success?: true) ])

      success, error = described_class.create_tag("v1.2.3", "Release v1.2.3")
      expect(success).to be true
    end

    it "returns error when tag creation fails" do
      allow(Open3).to receive(:capture3).with("git", "tag", "v1.2.3")
        .and_return([ "", "error: tag already exists", double(success?: false) ])

      success, error = described_class.create_tag("v1.2.3")
      expect(success).to be false
      expect(error).to include("error")
    end
  end

  describe ".push_tag" do
    it "pushes tag successfully" do
      allow(Open3).to receive(:capture3).with("git", "push", "origin", "v1.2.3")
        .and_return([ "", "", double(success?: true) ])

      success, error = described_class.push_tag("v1.2.3")
      expect(success).to be true
      expect(error).to be_empty
    end

    it "returns error when push fails" do
      allow(Open3).to receive(:capture3).with("git", "push", "origin", "v1.2.3")
        .and_return([ "", "error: failed to push", double(success?: false) ])

      success, error = described_class.push_tag("v1.2.3")
      expect(success).to be false
      expect(error).to include("error")
    end

    it "uses custom remote" do
      allow(Open3).to receive(:capture3).with("git", "push", "upstream", "v1.0.0")
        .and_return([ "", "", double(success?: true) ])

      success, _error = described_class.push_tag("v1.0.0", remote: "upstream")
      expect(success).to be true
    end
  end
end
