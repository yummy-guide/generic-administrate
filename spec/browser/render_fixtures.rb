# frozen_string_literal: true

# ブラウザで動かすテスト(spec/browser/*.spec.js)用に、実際の form partial を描画した HTML を tmp/browser_fixtures に出力する
require "bundler/setup"
require "active_support"
require "active_support/core_ext"
require "active_model"
require "action_controller"
require "action_view"
require "fileutils"

require_relative "../../lib/generic/administrate"
Dir[File.expand_path("../../app/**/*.rb", __dir__)].sort.each { |path| require path }
require_relative "../support/image_uploader_rendering"

output_dir = File.expand_path("../../tmp/browser_fixtures", __dir__)
FileUtils.mkdir_p(output_dir)

fixtures = {
  "image_uploader_multiple" => { options: { multiple: true, max_uploads: 3 } },
  "image_uploader_multiple_saved" => { options: { multiple: true, max_uploads: 3 }, saved_count: 1 },
  "image_uploader_multiple_saved_over_limit" => { options: { multiple: true, max_uploads: 3 }, saved_count: 4 },
  "image_uploader_new_limit_saved_many" => {
    options: { multiple: true, max_uploads: :unlimited, max_new_uploads: 3 }, saved_count: 6
  },
  "image_uploader_png_only" => { options: { multiple: true, max_uploads: 3, accept: "image/png, .webp" } },
  "image_uploader_single" => { options: {} },
  "image_uploader_single_saved" => { options: {}, saved_count: 1 }
}

fixtures.each do |name, args|
  html = <<~HTML
    <!doctype html>
    <html>
    <head><meta charset="utf-8"></head>
    <body>
      <form action="/submit" method="post" enctype="multipart/form-data">
        #{ImageUploaderRendering.render_form(**args)}
        <button type="submit">Submit</button>
      </form>
    </body>
    </html>
  HTML
  File.write(File.join(output_dir, "#{name}.html"), html)
end

puts "Rendered #{fixtures.size} fixtures to #{output_dir}"
