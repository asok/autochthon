# frozen_string_literal: true

require 'erb'
require 'json'
require 'rack'
require_relative 'annotator'
require_relative 'edit_mode'

module Autochthon
  # Rack middleware for in-context editing. In edit mode it annotates the
  # translations the app renders (see Annotator) and injects, before </body>
  # of an HTML response, the key table mapping marker ids to {key, locale}
  # plus the dialog and editor scripts served from the mount point.
  #
  # The key table is a non-executable JSON block and the scripts are external
  # and same-origin, so the page keeps working under a strict CSP.
  class Middleware
    BODY_END = %r{</body>}i

    def initialize(app)
      @app = app
    end

    def call(env)
      request = Rack::Request.new(env)
      return @app.call(env) unless EditMode.enabled_for?(request)

      annotator = Annotator.new
      html = nil
      status, headers, body = Annotator.annotating(annotator) do
        status, headers, body = @app.call(env)
        next [status, headers, body] unless injectable?(headers)

        # Read inside the block: the body may render (and translate) lazily.
        html = read(body)
        [status, headers, [html]]
      end

      # A page that translated nothing has nothing to edit: left unchanged.
      table = annotator.table
      return [status, headers, body] if html.nil? || table.empty?

      inject(html, table, mount_path(request))
      headers['content-length'] = html.bytesize.to_s if headers.key?('content-length')
      [status, headers, body]
    end

    private

    def injectable?(headers)
      headers['content-type'].to_s.start_with?('text/html') && !headers.key?('content-encoding')
    end

    def read(body)
      html = +''
      body.each { |chunk| html << chunk }
      html
    ensure
      body.close if body.respond_to?(:close)
    end

    # Inserts the snippet before the last </body>, if the page has one.
    def inject(html, table, mount_path)
      index = html.rindex(BODY_END)
      html.insert(index, snippet(table, mount_path)) if index
    end

    def mount_path(request)
      "#{request.script_name}#{Autochthon.mount_point}".chomp('/')
    end

    def snippet(table, mount_path)
      path = ERB::Util.html_escape(mount_path)

      %(<script type="application/json" id="autochthon-keys">#{json_for_script(table)}</script>) +
        %(<script src="#{path}/dialog.js" defer></script>) +
        %(<script src="#{path}/editor.js" data-mount-point="#{path}" defer></script>)
    end

    # JSON that cannot end its <script> element or open a comment in it.
    def json_for_script(object)
      JSON.generate(object).gsub(/[<>&  ]/) { |char| format('\\u%04x', char.ord) }
    end
  end
end
