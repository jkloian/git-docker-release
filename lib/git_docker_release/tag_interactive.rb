# frozen_string_literal: true

require_relative "tag_util"

module GitDockerRelease
  class TagInteractive
    def self.run(rc_branch: "staging", production_branch: "master", remote: "origin")
      new(rc_branch: rc_branch, production_branch: production_branch, remote: remote).run
    end

    def initialize(rc_branch:, production_branch:, remote:)
      @rc_branch = rc_branch
      @production_branch = production_branch
      @remote = remote
    end

    def run
      puts "\n🏷️  Git Tagging Utility"
      puts "=" * 50

      current_branch = TagUtil.get_current_branch
      puts "\n📍 Current branch: #{current_branch || 'unknown'}"

      tags_data = TagUtil.parse_all_tags
      rc_tags = tags_data[:rc]
      production_tags = tags_data[:production]

      puts "\n📋 Latest tags:"
      if production_tags.any?
        latest_prod = TagUtil.find_latest_production(production_tags)
        puts "   Production: #{latest_prod[0]}" if latest_prod
      end
      if rc_tags.any?
        latest_rc = rc_tags.max_by { |_, p| [ p[:major], p[:minor], p[:patch], p[:rc] || 0 ] }
        puts "   RC: #{latest_rc[0]}" if latest_rc
      end
      puts "   (no tags found)" if rc_tags.empty? && production_tags.empty?

      puts "\n🎯 What type of tag would you like to create?"
      puts "   1) Release Candidate (RC) tag"
      puts "   2) Production tag"
      print "\n   Select option (1 or 2): "
      choice = $stdin.gets.chomp.strip

      case choice
      when "1"
        handle_rc_tag(tags_data, current_branch)
      when "2"
        handle_production_tag(tags_data, current_branch)
      else
        puts "\n❌ Invalid choice. Exiting."
        exit 1
      end
    end

    private

    attr_reader :rc_branch, :production_branch, :remote

    def handle_rc_tag(tags_data, current_branch)
      puts "\n🔖 Release Candidate Tag"
      puts "-" * 50

      validation = TagUtil.validate_branch_for_tag(current_branch, :rc, rc_branch: rc_branch, production_branch: production_branch)
      unless validation[:valid]
        print validation[:warning]
        response = $stdin.gets.chomp.strip.downcase
        unless response == "y" || response == "yes"
          puts "\n❌ Cancelled. RC tags should be created from '#{rc_branch}' branch."
          exit 1
        end
      end

      suggested = TagUtil.suggest_next_rc(tags_data)
      puts "\n💡 Suggested next RC tag: #{suggested}"

      rc_tags = tags_data[:rc]
      tag_name = if rc_tags.any?
        latest_rc = rc_tags.max_by { |_, p| [ p[:major], p[:minor], p[:patch], p[:rc] || 0 ] }
        latest_rc_parsed = latest_rc[1]
        next_rc = latest_rc_parsed[:rc] + 1
        increment_suggestion = "v#{latest_rc_parsed[:major]}.#{latest_rc_parsed[:minor]}.#{latest_rc_parsed[:patch]}rc#{next_rc}"

        if increment_suggestion == suggested
          prompt_rc_two_options(suggested)
        else
          prompt_rc_three_options(increment_suggestion, suggested)
        end
      else
        prompt_rc_two_options(suggested)
      end

      confirm_and_create_tag(tag_name, :rc)
    end

    def prompt_rc_two_options(suggested)
      puts "\n   Options:"
      puts "   1) Use suggested: #{suggested}"
      puts "   2) Enter custom tag"
      print "\n   Select option (1 or 2): "
      rc_choice = $stdin.gets.chomp.strip

      case rc_choice
      when "1"
        suggested
      when "2"
        print "\n   Enter tag name (e.g., v1.0.0rc1): "
        tag_name = $stdin.gets.chomp.strip
        unless tag_name.match?(/^v\d+\.\d+\.\d+rc\d+$/)
          puts "\n❌ Invalid RC tag format. Expected format: vX.Y.ZrcN"
          exit 1
        end
        tag_name
      else
        puts "\n❌ Invalid choice. Exiting."
        exit 1
      end
    end

    def prompt_rc_three_options(increment_suggestion, suggested)
      puts "\n   Options:"
      puts "   1) Increment latest RC: #{increment_suggestion}"
      puts "   2) Use suggested (based on newer version): #{suggested}"
      puts "   3) Enter custom tag"
      print "\n   Select option (1, 2, or 3): "
      rc_choice = $stdin.gets.chomp.strip

      case rc_choice
      when "1"
        increment_suggestion
      when "2"
        suggested
      when "3"
        print "\n   Enter tag name (e.g., v1.5.0rc1): "
        tag_name = $stdin.gets.chomp.strip
        unless tag_name.match?(/^v\d+\.\d+\.\d+rc\d+$/)
          puts "\n❌ Invalid RC tag format. Expected format: vX.Y.ZrcN"
          exit 1
        end
        tag_name
      else
        puts "\n❌ Invalid choice. Exiting."
        exit 1
      end
    end

    def handle_production_tag(tags_data, current_branch)
      puts "\n🚀 Production Tag"
      puts "-" * 50

      validation = TagUtil.validate_branch_for_tag(current_branch, :production, rc_branch: rc_branch, production_branch: production_branch)
      unless validation[:valid]
        print validation[:warning]
        response = $stdin.gets.chomp.strip.downcase
        unless response == "y" || response == "yes"
          puts "\n❌ Cancelled. Production tags should be created from '#{production_branch}' branch."
          exit 1
        end
      end

      production_tags = tags_data[:production]
      tag_name = if production_tags.empty?
        puts "\n💡 No production tags found. Suggesting: v1.0.0"
        "v1.0.0"
      else
        latest_prod = TagUtil.find_latest_production(production_tags)
        latest_prod_tag = latest_prod[0]
        latest_prod_parsed = latest_prod[1]

        bumps = TagUtil.suggest_production_bumps(latest_prod_tag, latest_prod_parsed)

        puts "\n💡 Latest production tag: #{latest_prod_tag}"
        puts "\n   Options:"
        puts "   1) Patch bump: #{bumps[:patch]}"
        puts "   2) Minor bump: #{bumps[:minor]}"
        puts "   3) Major bump: #{bumps[:major]}"
        puts "   4) Enter custom tag"
        print "\n   Select option (1, 2, 3, or 4): "
        prod_choice = $stdin.gets.chomp.strip

        case prod_choice
        when "1"
          bumps[:patch]
        when "2"
          bumps[:minor]
        when "3"
          bumps[:major]
        when "4"
          print "\n   Enter tag name (e.g., v1.2.3): "
          t = $stdin.gets.chomp.strip
          unless t.match?(/^v\d+\.\d+\.\d+$/)
            puts "\n❌ Invalid production tag format. Expected format: vX.Y.Z"
            exit 1
          end
          t
        else
          puts "\n❌ Invalid choice. Exiting."
          exit 1
        end
      end

      confirm_and_create_tag(tag_name, :production)
    end

    def confirm_and_create_tag(tag_name, _tag_type)
      puts "\n📝 Selected tag: #{tag_name}"
      print "\n   Create this tag? (y/N): "
      confirm = $stdin.gets.chomp.strip.downcase

      unless confirm == "y" || confirm == "yes"
        puts "\n❌ Cancelled."
        exit 0
      end

      existing_tags = TagUtil.get_all_tags
      if existing_tags.include?(tag_name)
        puts "\n❌ Error: Tag '#{tag_name}' already exists."
        exit 1
      end

      success, error = TagUtil.create_tag(tag_name)
      unless success
        puts "\n❌ Error creating tag: #{error}"
        exit 1
      end

      puts "\n✅ Tag '#{tag_name}' created successfully!"

      print "\n   Push tag to remote? (y/N): "
      push_confirm = $stdin.gets.chomp.strip.downcase

      if push_confirm == "y" || push_confirm == "yes"
        success, err = TagUtil.push_tag(tag_name, remote: remote)
        if success
          puts "\n✅ Tag '#{tag_name}' pushed to remote successfully!"
        else
          puts "\n❌ Error pushing tag: #{err}"
          exit 1
        end
      else
        puts "\n💡 Tag created locally. Push manually with: git push #{remote} #{tag_name}"
      end
    end
  end
end
