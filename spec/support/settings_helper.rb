module SettingsHelper

  # Changes Minidusen's settings for the given block and restores them afterwards
  def with_minidusen_settings(settings)
    previous_settings = settings.keys.to_h { |name| [name, Minidusen.send(name)] }
    settings.each { |name, value| Minidusen.send("#{name}=", value) }
    yield
  ensure
    previous_settings&.each { |name, value| Minidusen.send("#{name}=", value) }
  end

end

RSpec.configure do |config|
  config.include SettingsHelper
end
