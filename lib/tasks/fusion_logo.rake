# The mailer layout shows the logo 120px wide; twice that keeps it sharp on a display
# that asks for two pixels per one. Sized in pixels rather than dpi because a mark
# drawn in a 20-unit viewBox has no physical size to resolve a dpi against.
raster_edge = 240

namespace :fusion_logo do
  desc "Redraw app/assets/images/logo.png from the logo in shared/_logo.html.erb"
  # bin/rails fusion_logo:rasterize
  #
  # Email carries no stylesheet, so the logo it shows is a raster rather than the
  # partial every page renders. This keeps the two from drifting: the partial is the
  # source and the png is redrawn from it. Standalone its currentColor strokes come
  # out black, which is what an email wants.
  #
  # It renders the application's own logo partial — shared/_logo.html.erb, the one file an
  # application changes to become its own brand — through the view paths, so an
  # application that has drawn its own logo gets that logo in its email, and one that
  # has not gets the fusion mark the partial still renders.
  #
  # Drawn by the vipsthumbnail command rather than by ruby-vips in this process, and
  # that is not a style choice. Active Storage calls Vips.block_untrusted(true) as it
  # loads, and libvips counts its svg loader among the untrusted ones — they are unsafe
  # on an upload from a stranger, which this is not, but the block is process-wide and
  # does not care. So reading this svg in-process fails in any application that has
  # Active Storage installed. A separate process has its own libvips and no such block,
  # which gets the picture drawn without anything switching that protection off.
  #
  # vipsthumbnail ships with libvips, so this asks for nothing ruby-vips did not already
  # require. The task is a development-time tool — the png it writes is committed — so a
  # command on PATH is a fair thing to expect.
  task rasterize: :environment do
    require "tempfile"

    raster = Rails.root.join("app/assets/images/logo.png")
    markup = ApplicationController.render(partial: "shared/logo", locals: { size: nil })

    # Cut out of the render rather than written whole: development annotates every
    # partial with an html comment naming its file, and a leading comment is enough for
    # the svg loader to refuse to recognise the format at all.
    svg = markup[/<svg\b.*<\/svg>/m]

    # A logo supplied as a raster is already what this task produces, and vipsthumbnail
    # would fail on an img tag rather than explain itself.
    unless svg
      abort "shared/_logo.html.erb renders no svg — a raster logo needs no rasterizing. " \
            "Put it at app/assets/images/logo.png yourself, sized #{raster_edge}px or wider."
    end

    Tempfile.create([ "logo", ".svg" ]) do |file|
      file.write svg
      file.flush

      # Sized by width, which suits both shapes the partial can hold: a square mark comes
      # out 240 square, a wide lockup 240 across. Drawn straight to that size rather
      # than rendered small and enlarged, which is the difference between crisp edges
      # and soft ones.
      unless system("vipsthumbnail", file.path, "--size", "#{raster_edge}x", "-o", raster.to_s)
        abort "vipsthumbnail could not draw the logo. It ships with libvips — install " \
              "that (brew install vips) if the command is missing."
      end
    end

    puts "Redrew shared/_logo.html.erb -> #{raster.relative_path_from(Rails.root)}"
  end
end
