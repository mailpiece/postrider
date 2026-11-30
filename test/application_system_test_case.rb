require "test_helper"
require "capybara/selenium/driver"

# Chrome 158 rejects Storage.clearDataForOrigin with the "*" origin, which Capybara 3.40's
# ChromeDriver#reset! sends after every system test, so each one errors in teardown with
# "invalid argument: * is not a valid URL" (teamcapybara/capybara#2865). Until a Capybara
# release fixes it, clear every cookie, and the local storage of the origins Capybara's server
# answers on, instead. Every page these tests load comes from that server, as 127.0.0.1 or as
# localhost, in any tab; an origin elsewhere would not be cleared. Remove this once Capybara is
# past 3.40.0 with the fix.
module ChromeResetWithoutWildcardOrigin
  private
    def execute_cdp(cmd, params = {})
      if cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"
        super("Network.clearBrowserCookies")
        if params[:storageTypes].to_s.include?("local_storage")
          app_server_origins.each { |origin| super(cmd, origin: origin, storageTypes: "local_storage") }
        end
      else
        super
      end
    end

    def app_server_origins
      port = Capybara.current_session.server&.port
      port ? [ "http://127.0.0.1:#{port}", "http://localhost:#{port}" ] : []
    end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcardOrigin)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  browser_options = Selenium::WebDriver::Chrome::Options.new.tap do |opts|
    opts.add_argument("--window-size=1200,800")
    opts.add_argument("--disable-extensions")
    # Keep background tabs at full priority
    opts.add_argument("--disable-renderer-backgrounding")
    # Don't treat an occluded window's foreground tab as backgrounded
    opts.add_argument("--disable-backgrounding-occluded-windows")
    # Auto-deny permission prompts
    opts.add_argument("--deny-permission-prompts")
    opts.add_argument("--enable-automation")

    # Apple Silicon containers may point this at Chromium (no arm64 Chrome build).
    opts.binary = ENV["CHROME_BINARY"] if ENV["CHROME_BINARY"]
  end

  Capybara.register_driver :chrome_headless do |app|
    browser_options.add_argument("--headless")
    Capybara::Selenium::Driver.new(app, browser: :chrome, options: browser_options)
  end

  Capybara.register_driver :chrome do |app|
    Capybara::Selenium::Driver.new(app, browser: :chrome, options: browser_options)
  end

  if ENV["SYSTEM_TESTS_BROWSER"]
    driven_by :chrome, screen_size: [ 1200, 1000 ]
  else
    driven_by :chrome_headless, screen_size: [ 1200, 1000 ]
  end

  private
    def sign_in_as(user)
      visit session_transfer_url(user.identity.transfer_id, script_name: nil)
      assert_current_path root_path
    end
end
