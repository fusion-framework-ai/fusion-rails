gem_root = File.expand_path("../..", __dir__)
partial = File.join(gem_root, "app", "views", "fusion", "_logo.html.erb")
raster = File.join(gem_root, "app", "assets", "images", "fusion-logo.png")

# The mailer layout shows the mark 120px wide; twice that keeps it sharp on a display
# that asks for two pixels per one. Sized in pixels rather than dpi because a mark
# drawn in a 20-unit viewBox has no physical size to resolve a dpi against.
raster_edge = 240

namespace :fusion_logo do
  desc "Redraw app/assets/images/fusion-logo.png from the mark in fusion/_logo.html.erb"
  # bin/rails fusion_logo:rasterise
  #
  # Email carries no stylesheet, so the mark it shows is a raster rather than the
  # partial every page renders. This keeps the two from drifting: the partial is the
  # source and the png is redrawn from it. Standalone its currentColor strokes come
  # out black, which is what an email wants.
  #
  # It writes into the gem's own assets, so run it against a working copy — from a
  # bundled install it would redraw the file inside the bundle.
  task :rasterise do
    require "erb"
    require "tempfile"
    require "vips"

    Tempfile.create([ "fusion-logo", ".svg" ]) do |file|
      file.write ERB.new(File.read(partial)).result_with_hash(size: nil)
      file.flush

      # Drawn straight to the size we want rather than rasterised small and enlarged,
      # which is the difference between crisp edges and soft ones. The first read is
      # only to learn how wide the mark calls itself.
      drawn_at = Vips::Image.new_from_file(file.path).width
      Vips::Image.new_from_file(file.path, scale: raster_edge.fdiv(drawn_at)).pngsave(raster)
    end

    puts "Redrew #{partial} -> #{raster}"
  end
end
