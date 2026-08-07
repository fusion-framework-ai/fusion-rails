# Merged into the host's importmap by the Railtie. Pinning under "controllers" is
# what makes the host's stock eagerLoadControllersFrom("controllers", …) find these
# without the application adding a single line.
pin_all_from File.expand_path("../app/javascript/controllers", __dir__),
             under: "controllers", to: "controllers"
