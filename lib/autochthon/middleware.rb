# frozen_string_literal: true

require 'erb'
require 'json'
require 'rack'
require_relative 'annotator'
require_relative 'edit_mode'
require_relative 'marker_stripper'
require_relative 'stripped_body'

module Autochthon
  # Rack middleware for in-context editing. In edit mode it annotates the
  # translations the app renders (see Annotator) and injects, before </body>
  # of an HTML response, the key table mapping marker ids to {key, locale}
  # plus the dialog and editor scripts served from the mount point.
  #
  # The key table is a non-executable JSON block and the scripts are external
  # and same-origin, so the page keeps working under a strict CSP.
  #
  # Markers are removed wherever the editor cannot decode them: from the
  # <script> and <style> contents of a page, from an HTML fragment, and from
  # every other body (JSON, CSV, files, streams), as it streams.
  class Middleware
    BODY_END = %r{</body>}i
    HTML = %r{\Atext/html}i
    SCRIPT_OR_STYLE = %r{(?<open><(?<tag>script|style)\b[^>]*>)(?<content>.*?)(?<close></\k<tag>\s*>)}mi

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
        next [status, headers, body] unless html?(headers) && strippable?(status, headers)

        # Read inside the block: the body may render (and translate) lazily.
        html = read(body)
        [status, headers, [html]]
      end

      if html
        prepare_page(html, annotator.table, mount_path(request), headers)
      elsif strippable?(status, headers) && !static_file?(body, annotator.table)
        body = strip_stream(body, headers)
      end
      [status, headers, body]
    end

    private

    def html?(headers)
      headers['content-type'].to_s.match?(HTML)
    end

    # A body that can carry markers the middleware can see: not one a
    # status forbids, nor an encoded (e.g. gzipped) one, nor a byte range,
    # whose content-range stripping would break.
    def strippable?(status, headers)
      status = status.to_i
      !Rack::Utils::STATUS_WITH_NO_ENTITY_BODY.key?(status) && status != 206 && !headers.key?('content-encoding')
    end

    # A file on disk, served while nothing was translated: it cannot hold
    # this request's markers, so it keeps its to_path and length. (A body
    # that renders as it streams, e.g. ActionController::Live's, may still
    # translate after the app returns: those are always stripped.)
    def static_file?(body, table)
      table.empty? && body.respond_to?(:to_path)
    end

    # A page that translated nothing has nothing to edit: left unchanged.
    # A page gets the editor and loses the markers in its scripts and styles;
    # a fragment (no </body>, so no editor to decode them) loses them all.
    def prepare_page(html, table, mount_path, headers)
      return if table.empty?

      if html.match?(BODY_END)
        strip_scripts_and_styles(html)
        inject(html, table, mount_path)
      else
        html.replace(MarkerStripper.strip(html))
      end
      headers['content-length'] = html.bytesize.to_s if headers.key?('content-length')
    end

    # Any other body (JSON, CSV, files, streams) is stripped as it streams;
    # its length changes, so content-length goes.
    def strip_stream(body, headers)
      headers.delete('content-length')
      StrippedBody.wrap(body)
    end

    def strip_scripts_and_styles(html)
      html.gsub!(SCRIPT_OR_STYLE) do
        match = Regexp.last_match
        "#{match[:open]}#{MarkerStripper.strip(match[:content])}#{match[:close]}"
      end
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
