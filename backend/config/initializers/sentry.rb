Sentry.init do |config|
  config.dsn = ENV["SENTRY_DSN"]
  config.send_default_pii = false
  config.before_send = lambda do |event, _hint|
    event.request = nil
    event.user = nil
    event
  end
end
