# frozen_string_literal: true

require 'securerandom'
require 'sinatra'
require 'sinatra/base'
require 'yaml'

require_relative 'context'
require_relative 'draw_data'
require_relative 'errors'
require_relative 'renderer'
require_relative 'screen_generator'
require_relative 'screenshot'

module TRMNLP
  class App < Sinatra::Base
    # Sinatra settings
    set :views, File.join(File.dirname(__FILE__), '..', '..', 'web', 'views')
    set :public_folder, File.join(File.dirname(__FILE__), '..', '..', 'web', 'public')
    # Sinatra only drops the session of a request another website sends; this app has none, so refuse the request.
    set :protection, reaction: :deny

    helpers do
      # Derived from the live request so it matches at authorize and exchange
      # time; this is the single URI the developer registers with the provider.
      def oauth_callback_uri = "#{request.base_url}/oauth/callback"
    end

    def initialize(*args)
      super

      @context = settings.context
      @poller = @context.poller
      @draw_data = DrawData.new(@context.user_data_assembler)
      @renderer = Renderer.new(config: @context.config, paths: @context.paths, user_data_assembler: @draw_data,
                               third_party_markup: @context.third_party_markup)
      @transform_pipeline = @context.transform_pipeline
      @watcher = @context.watcher
      @oauth_session = @context.oauth_session
      # Keyed by state. A shared hash (built once) survives Sinatra's
      # per-request dup, like @live_reload_clients below.
      @oauth_state = {}
      @screenshot = Screenshot.new(pool: settings.browser_pool)

      @poller.poll_data

      @watcher.start if @context.config.project.live_render?

      @config_lock = Mutex.new
      @live_reload_clients = []
      @watcher.on_change do |view, user_data|
        payload = {
          'type' => 'reload',
          'view' => view,
          'user_data' => user_data
        }
        message = "data: #{payload.to_json}\n\n"
        @live_reload_clients.each { |queue| queue << message }
      end
    end

    # The plugin's sandboxed page sends this Origin. Codespaces has only the looser protection, which lets it through.
    before { halt 403 if (request.post? || request.patch?) && request.env['HTTP_ORIGIN'] == 'null' }

    # Only what draws the data: the page also looks for changed files every second, in the middle of a draw.
    before(%r{/render/.+|/api/status}) { @draw_data.start(params['revision']) }

    post('/webhook') { halt_with_json(*@context.webhook_receiver.call(request.body.read, params.to_h)) }

    post('/callback') { halt_with_json(*@context.async_callback.call(request.body.read, params['v'])) }

    ['/', *Screen.names.map { "/#{it}" }].each do |path|
      get path do
        @context.third_party_markup&.refresh
        send_file File.join(settings.public_folder, 'workspace.html')
      end
    end

    get('/overrides') { halt_with_json(200, settings.asset_cache.served_overrides) }

    get('/overrides/*') { settings.asset_cache.override_response(request.path_info, request.user_agent) || halt(502) }

    get '/data' do
      content_type :json
      # Always new data, as a webhook post or an edit may have changed it since the draw.
      JSON.pretty_generate(merge_variables(@context.user_data_assembler))
    end

    get '/api/status' do
      # Measured on compact JSON, the way the hosted service sizes merge variables.
      payload_size = JSON.generate(merge_variables(@draw_data)).bytesize
      halt_with_json(200, payload_size:, transform_error:)
    end

    # Live reload uses rack.hijack so the Puma worker thread is released the
    # instant we have the raw socket — broadcasting then runs on our own
    # thread, never competing with HTTP request workers. Adapted from the
    # Faye::EventSource pattern in faye-websocket (lib/faye/rack_stream.rb)
    # but without the EventMachine dependency: where Faye uses EM.attach to
    # get a reactor callback on socket close, we detect close synchronously
    # via the IOError/EPIPE raised by the next heartbeat write.
    HEARTBEAT_SECONDS = 5

    get '/live_reload' do
      hijack = env['rack.hijack']
      halt 500, 'rack.hijack unavailable' unless hijack
      hijack.call
      io = env['rack.hijack_io']

      queue = Thread::Queue.new
      @live_reload_clients << queue

      Thread.new do
        io.write("HTTP/1.1 200 OK\r\n" \
                 "Content-Type: text/event-stream\r\n" \
                 "Cache-Control: no-cache\r\n" \
                 "Connection: close\r\n\r\n")
        run_live_reload_loop(io, queue)
      rescue IOError, Errno::EPIPE, Errno::ECONNRESET
        # client disconnected mid-write — normal termination
      ensure
        @live_reload_clients.delete(queue)
        io.close
      end

      # -1 status tells the server we've hijacked the response. The body
      # is never iterated; the thread above owns the socket from here.
      [-1, {}, []]
    end

    get '/poll' do
      @poller.poll_data
      @context.third_party_markup&.refresh
      redirect back
    end

    # API: current project config (custom field values) plus the plugin's
    # field definitions, so the editor can render plugin-declared fields.
    get '/api/config' do
      content_type :json

      # author_bio is informational-only — not a data field a user can set.
      plugin = @context.config.plugin
      plugin_fields = plugin.custom_field_definitions.reject { |field| field['field_type'] == 'author_bio' }

      {
        plugin_id: plugin.id,
        plugin_name: plugin.settings['name'],
        live_render: @context.config.project.live_render?,
        oauth: { configured: @oauth_session.configured?, connected: @oauth_session.connected? },
        custom_fields: @context.config.project.custom_fields,
        plugin_fields: plugin_fields
      }.to_json
    end

    # API: update the project config's custom_fields in .trmnlp.yml
    patch '/api/config' do
      changes = validate_custom_fields!(request.body.read)

      @config_lock.synchronize { save_custom_fields(changes) }

      # Re-poll so URLs/headers pick up the new values
      @poller.poll_data

      halt_with_json(200, success: true, custom_fields: @context.config.project.custom_fields)
    rescue InvalidCustomFields => e
      halt_with_json(400, error: e.message)
    rescue StandardError => e
      halt_with_json(500, error: e.message)
    end

    get '/oauth/connect' do
      halt 400, 'OAuth is not configured. Add the oauth_* keys to src/settings.yml.' unless @oauth_session.configured?

      state = SecureRandom.hex(16)
      if @oauth_session.pkce?
        verifier = OAuth::Pkce.verifier
        challenge = OAuth::Pkce.challenge(verifier)
      end
      @oauth_state[state] = verifier
      redirect @oauth_session.authorize_url(redirect_uri: oauth_callback_uri, state:, code_challenge: challenge)
    end

    get '/oauth/callback' do
      halt_with_text(400, "OAuth provider returned an error: #{params[:error]}") if params[:error]
      # Some providers (SolarEdge) send no state back, so use the connection started last.
      state = params.fetch(:state) { @oauth_state.keys.last }
      verifier = @oauth_state.delete(state) { halt 400, 'OAuth state mismatch. Restart at /oauth/connect.' }
      @oauth_session.complete(code: params[:code], redirect_uri: oauth_callback_uri, code_verifier: verifier)
      @poller.poll_data
      redirect '/'
    rescue StandardError => e
      halt_with_text(502, "OAuth token exchange failed: #{e.message}")
    end

    get '/oauth/disconnect' do
      @oauth_session.disconnect
      redirect '/'
    end

    Screen.all.each do |screen|
      view = screen.name
      get "/render/#{view}.html" do
        # Its own origin, as on TRMNL: a script in the markup or the polled data cannot read /data or /api/config.
        headers 'content-security-policy' => 'sandbox allow-scripts'
        html = Screenshot.live_preview(@renderer.render_full_page(view, params), transform_error:)
        settings.asset_cache.point_overrides_at(html, overrides: @context.config.project.asset_overrides)
      end

      get "/render/#{view}.png" do
        @view = view
        html = @renderer.render_full_page(view, params)
        html = settings.asset_cache.rewrite_if_configured(html, overrides: @context.config.project.asset_overrides)
        temp_image = render_png(html, params)

        send_file temp_image.path, type: 'image/png', disposition: 'inline'

        temp_image.close
        temp_image.unlink
      rescue TestingError => e
        halt_with_text(400, e.message)
      end
    end

    private

    def halt_with_json(status_code, body) = halt(status_code, { 'content-type' => 'application/json' }, body.to_json)

    # Plain text, because the body can repeat the address, and as HTML a script in it would run.
    def halt_with_text(status_code, body) = halt(status_code, { 'content-type' => 'text/plain' }, body)

    def device = @draw_data.device_from_params(params)

    def merge_variables(source)
      @context.third_party_markup&.preview_merge_variables(device:) || source.call(device:)
    end

    def transform_error = @draw_data.transform_error(device:)

    def save_custom_fields(changes)
      config_path = @context.paths.trmnlp_config
      config = read_project_config(config_path)
      removed, saved = changes.partition { |_, value| value.nil? }.map(&:to_h)
      config['custom_fields'] = config.fetch('custom_fields', {}).except(*removed.keys).merge(saved)
      config_path.write(YAML.dump(config))
      @context.config.project.reload!
    end

    # Validates the incoming custom-fields payload, raising InvalidCustomFields
    # (reported to the user as a 400) on bad input. JSON.parse only yields
    # strings, numbers, booleans, nil, arrays, and hashes — all of which
    # Config::Project#custom_fields can stringify — so the meaningful checks
    # are the payload shape and the field names.
    def validate_custom_fields!(body)
      custom_fields = parse_json_object(body).fetch('custom_fields', {})

      unless custom_fields.is_a?(Hash)
        raise InvalidCustomFields, 'custom_fields must be a JSON object of field name/value pairs'
      end

      raise InvalidCustomFields, 'custom field names cannot be blank' if custom_fields.keys.any? { |k| k.strip.empty? }

      custom_fields
    end

    def parse_json_object(body)
      json = JSON.parse(body)
      raise InvalidCustomFields, 'request body must be a JSON object' unless json.is_a?(Hash)

      json
    rescue JSON::ParserError => e
      raise InvalidCustomFields, "request body is not valid JSON: #{e.message}"
    end

    # Mirrors Config::Project#reload! so a round-trip through the editor
    # preserves whatever else lives in .trmnlp.yml.
    def read_project_config(config_path)
      return {} unless config_path.exist?

      YAML.safe_load_file(config_path, permitted_classes: [Date, Time]) || {}
    end

    # On timeout (queue idle), a colon-prefixed SSE comment line both
    # keeps proxies awake and surfaces a dead client via the next
    # io.write — the route's outer rescue then cleans up.
    def run_live_reload_loop(io, queue)
      loop do
        message = queue.pop(timeout: HEARTBEAT_SECONDS)
        io.write(message || ": heartbeat\n\n")
      end
    end

    # Request-scoped (width, height, depth, palette), so built here and not on the Context every command shares.
    def render_png(html, params)
      size = [params[:width]&.to_i, params[:height]&.to_i]
      width, height = params[:orientation] == 'portrait' ? size.reverse : size
      ScreenGenerator.new(html, screenshot: @screenshot, width:, height:,
                                color_depth: params[:color_depth]&.to_i, palette_id: params[:palette]).process
    end
  end
end
