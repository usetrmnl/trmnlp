# frozen_string_literal: true

require_relative 'base'
require_relative '../api_client'
require_relative '../browser_pool'
require_relative '../firefox_driver'
require_relative '../testing/asset_cache'

module TRMNLP
  module Commands
    class Serve < Base
      Options = Data.define(:dir, :quiet, :bind, :port)

      def call
        context.validate!
        context.config.project.asset_overrides
        report_form_field_warnings
        report_framework_version_warning

        # Must come AFTER parsing options
        require_relative '../app'

        # Now we can configure things
        App.set(:context, context)
        @asset_cache = Testing::AssetCache.new(dir: context.paths.cache_dir.join('assets')).start
        App.set(:asset_cache, @asset_cache)
        App.set(:browser_pool, BrowserPool.new(driver_factory: FirefoxDriver.method(:build)))
        App.set(:bind, options.bind)
        App.set(:port, options.port)
        context.async_callback.server_url = "http://#{callback_host}:#{options.port}"
        # Each live-reload SSE connection holds a Puma thread for the tab's
        # lifetime; the default 0:5 pool runs out fast with multiple tabs open.
        App.set(:server_settings, Threads: '1:16')
        trust_codespaces_proxy if codespaces?

        # Finally, start the app!
        App.run!
      ensure
        @asset_cache&.stop
      end

      private

      def callback_host = options.bind == '0.0.0.0' ? 'localhost' : options.bind

      # Codespaces forwards the dev port through a signed-in proxy whose Host header Sinatra rejects.
      def codespaces? = ENV['CODESPACES'] == 'true'

      def trust_codespaces_proxy
        App.set(:host_authorization, { allow_if: ->(_env) { true } })
        App.set(:protection, true)
      end
    end
  end
end
