# frozen_string_literal: true

class AutoControllerGenerator < Rails::Generators::Base
  source_root File.expand_path("templates", __dir__)

  def copy_layouts
    copy_file "layouts/auto.html.erb", "app/views/layouts/auto.html.erb"
    copy_file "layouts/_sidebar.html.erb", "app/views/layouts/_sidebar.html.erb"
    copy_file "layouts/_navbar.html.erb", "app/views/layouts/_navbar.html.erb"
    copy_file "layouts/navbar/_logo.html.erb", "app/views/layouts/navbar/_logo.html.erb"
    copy_file "layouts/navbar/_user.html.erb", "app/views/layouts/navbar/_user.html.erb"
    copy_file "layouts/_theme_picker.html.erb", "app/views/layouts/_theme_picker.html.erb"
  end

  def copy_tailwind_files
    copy_file "tailwind/themes.css", "app/assets/tailwind/themes.css"
    app_css = File.join(destination_root, "app/assets/tailwind/application.css")
    if File.exist?(app_css)
      content = File.read(app_css)
      unless content.include?("./themes.css")
        template_content = File.read(File.join(self.class.source_root, "tailwind/application.css"))
        # Everything after the first @import "tailwindcss"; line
        fusion_additions = template_content.sub(%r{\A@import "tailwindcss";\n}, "")
        inject_into_file "app/assets/tailwind/application.css", fusion_additions, after: %(@import "tailwindcss";\n)
      end
    else
      copy_file "tailwind/application.css", "app/assets/tailwind/application.css"
    end
    copy_file "tailwind/fusion-auto-controller.html", "app/views/layouts/fusion-auto-controller.safelist.html"
    directory "tailwind/vendor", "app/assets/tailwind/vendor"
  end

  # The mark itself lives in the gem, drawn in currentColor so it follows the theme. What
  # an application owns is which logo is its own, and that decision is this one file —
  # not a copy of the artwork in every app that installs us.
  def copy_logo
    copy_file "shared/_logo.html.erb", "app/views/shared/_logo.html.erb"
  end

  # The fusion mark as the browser tab's and the home screen's icon, in place of the
  # red dot `rails new` leaves. An icon the application has drawn itself is kept.
  def copy_icons
    %w[ icon.svg icon.png ].each do |icon|
      installed = File.join(destination_root, "public", icon)
      next if File.exist?(installed) && !rails_default_icon?(installed)

      copy_file "public/#{icon}", "public/#{icon}", force: true
    end
  end

  def copy_application_helper
    dest = "app/helpers/application_helper.rb"
    if File.exist?(File.join(destination_root, dest))
      content = File.read(File.join(destination_root, dest))
      # Skip if the file has meaningful content beyond an empty module
      if content.match?(/def\s+\w+/)
        say_status :skip, dest, :yellow
        return
      end
    end
    copy_file "helpers/application_helper.rb", dest
  end

  # The page assertions read the markup these views emit, so the views bring them:
  # one require in the test helper, once.
  def require_page_assertions
    helper = File.join(destination_root, "test/test_helper.rb")
    return unless File.exist?(helper)
    return if File.read(helper).include?('require "fusion_rails/testing"')

    append_to_file "test/test_helper.rb", %(
require "fusion_rails/testing"
)
  end

  def inject_has_auto_controller
    inject_into_class "app/models/application_record.rb", "ApplicationRecord", "  include AutoControllable\n" unless File.read(File.join(destination_root, "app/models/application_record.rb")).include?("AutoControllable")
  end

  def inject_draw_routes
    routes_file = File.join(destination_root, "config/routes.rb")
    return if File.read(routes_file).include?("AutoController.draw_routes")

    inject_into_file "config/routes.rb", after: "Rails.application.routes.draw do\n" do
      "  AutoController.draw_routes(self)\n\n"
    end
  end

  private
    def rails_default_icon?(path)
      default = File.join(Gem.loaded_specs["railties"].full_gem_path, "lib/rails/generators/rails/app/templates/public", File.basename(path))
      File.exist?(default) && File.binread(default).strip == File.binread(path).strip
    end
end
