# frozen_string_literal: true

require "open3"

module GitDockerRelease
  class TagUtil
    def self.parse_tag(tag)
      return nil unless tag&.match?(/^v\d+\.\d+\.\d+/)

      if tag.include?("rc")
        match = tag.match(/^v(\d+)\.(\d+)\.(\d+)rc(\d+)$/)
        return nil unless match

        {
          type: :rc,
          major: match[1].to_i,
          minor: match[2].to_i,
          patch: match[3].to_i,
          rc: match[4].to_i,
          full: tag
        }
      else
        match = tag.match(/^v(\d+)\.(\d+)\.(\d+)$/)
        return nil unless match

        {
          type: :production,
          major: match[1].to_i,
          minor: match[2].to_i,
          patch: match[3].to_i,
          rc: nil,
          full: tag
        }
      end
    end

    def self.get_all_tags
      stdout, _stderr, status = Open3.capture3("git", "tag", "--sort=-version:refname")
      return [] unless status.success?

      stdout.split("\n").map(&:strip).reject(&:empty?)
    end

    def self.parse_all_tags
      tags = get_all_tags
      parsed = tags.map { |t| [ t, parse_tag(t) ] }.reject { |_, p| p.nil? }.to_h

      {
        all: parsed,
        rc: parsed.select { |_, p| p[:type] == :rc },
        production: parsed.select { |_, p| p[:type] == :production }
      }
    end

    def self.find_latest_rc_for_version(major, minor, patch, rc_tags)
      matching = rc_tags.select do |_, parsed|
        parsed[:major] == major && parsed[:minor] == minor && parsed[:patch] == patch
      end

      return nil if matching.empty?

      matching.max_by { |_, parsed| parsed[:rc] }
    end

    def self.find_latest_production(production_tags)
      return nil if production_tags.empty?

      production_tags.max_by do |_, parsed|
        [ parsed[:major], parsed[:minor], parsed[:patch] ]
      end
    end

    def self.suggest_next_rc(tags_data)
      rc_tags = tags_data[:rc]
      production_tags = tags_data[:production]

      latest_rc = rc_tags.any? ? rc_tags.max_by { |_, p| [ p[:major], p[:minor], p[:patch], p[:rc] || 0 ] } : nil
      latest_prod = production_tags.any? ? find_latest_production(production_tags) : nil

      if latest_rc && latest_prod
        rc_parsed = latest_rc[1]
        prod_parsed = latest_prod[1]

        rc_version = [ rc_parsed[:major], rc_parsed[:minor], rc_parsed[:patch] ]
        prod_version = [ prod_parsed[:major], prod_parsed[:minor], prod_parsed[:patch] ]

        if (prod_version <=> rc_version) == 1
          "v#{prod_parsed[:major]}.#{prod_parsed[:minor]}.#{prod_parsed[:patch] + 1}rc1"
        else
          next_rc = rc_parsed[:rc] + 1
          "v#{rc_parsed[:major]}.#{rc_parsed[:minor]}.#{rc_parsed[:patch]}rc#{next_rc}"
        end
      elsif latest_rc
        rc_parsed = latest_rc[1]
        next_rc = rc_parsed[:rc] + 1
        "v#{rc_parsed[:major]}.#{rc_parsed[:minor]}.#{rc_parsed[:patch]}rc#{next_rc}"
      elsif latest_prod
        prod_parsed = latest_prod[1]
        "v#{prod_parsed[:major]}.#{prod_parsed[:minor]}.#{prod_parsed[:patch] + 1}rc1"
      else
        "v1.0.0rc1"
      end
    end

    def self.suggest_production_bumps(_latest_prod_tag, latest_prod_parsed)
      {
        patch: "v#{latest_prod_parsed[:major]}.#{latest_prod_parsed[:minor]}.#{latest_prod_parsed[:patch] + 1}",
        minor: "v#{latest_prod_parsed[:major]}.#{latest_prod_parsed[:minor] + 1}.0",
        major: "v#{latest_prod_parsed[:major] + 1}.0.0"
      }
    end

    def self.get_current_branch
      stdout, _stderr, status = Open3.capture3("git", "branch", "--show-current")
      return nil unless status.success?

      stdout.strip
    end

    def self.validate_branch_for_tag(branch, tag_type, rc_branch: "staging", production_branch: "master")
      if tag_type == :rc && branch != rc_branch
        {
          valid: false,
          warning: "⚠️  WARNING: RC tags are typically created from the '#{rc_branch}' branch.\n" \
                   "   You are currently on: '#{branch}'\n" \
                   "   Continue anyway? (y/N): "
        }
      elsif tag_type == :production && branch != production_branch
        {
          valid: false,
          warning: "⚠️  WARNING: Production tags are typically created from the '#{production_branch}' branch.\n" \
                   "   You are currently on: '#{branch}'\n" \
                   "   Continue anyway? (y/N): "
        }
      else
        { valid: true, warning: nil }
      end
    end

    def self.create_tag(tag_name, message = nil)
      cmd = [ "git", "tag", tag_name ]
      cmd += [ "-m", message ] if message
      _stdout, stderr, status = Open3.capture3(*cmd)
      [ status.success?, stderr ]
    end

    def self.push_tag(tag_name, remote: "origin")
      _stdout, stderr, status = Open3.capture3("git", "push", remote, tag_name)
      [ status.success?, stderr ]
    end
  end
end
