Rails.application.config.fusion_user.companion_services = {
  reports: { return_to: "https://reports.example.com/session", secret: "reports-secret" },
  forecasts: { return_to: "https://forecasts.example.com/session?from=app", secret: "forecasts-secret" },
  # As an environment that sets no secret leaves it.
  notebooks: { return_to: "https://notebooks.example.com/session", secret: nil }
}
