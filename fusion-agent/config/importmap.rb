# Merged into the host's importmap by the Railtie, exactly as fusion-rails' own
# map is: pinning under "controllers" is what makes the host's stock
# eagerLoadControllersFrom("controllers", …) find these without the application
# adding a single line.
pin_all_from File.expand_path("../app/javascript/controllers", __dir__),
             under: "controllers", to: "controllers"
