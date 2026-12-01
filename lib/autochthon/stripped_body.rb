# frozen_string_literal: true

require_relative 'marker_stripper'

module Autochthon
  # A Rack response body that streams another body with the Annotator's
  # markers removed (MarkerStripper), chunk by chunk, so a large file or a
  # long-running stream is never read into memory.
  #
  # It drops to_path and to_ary: a server serving the file from disk, or the
  # array as it is, would skip the stripping.
  class StrippedBody
    # Wraps an enumerable body (#each) or a streaming one (#call).
    def self.wrap(body)
      body.respond_to?(:each) ? Enumerable.new(body) : Streaming.new(body)
    end

    # Calls the body's close, if it has one, as Rack requires.
    module Closing
      def close
        @body.close if @body.respond_to?(:close)
      end
    end

    # An enumerable body: each yields the stripped chunks.
    class Enumerable
      include Closing

      def initialize(body)
        @body = body
      end

      def each
        stripper = MarkerStripper.new
        @body.each do |chunk|
          stripped = stripper.call(chunk)
          yield stripped unless stripped.empty?
        end
        rest = stripper.finish
        yield rest unless rest.empty?
      end
    end

    # A streaming body: called with the server's stream, it calls the body
    # with a stream that strips what is written to it.
    class Streaming
      def initialize(body)
        @body = body
      end

      def call(stream)
        @body.call(Stream.new(stream))
      end
    end

    # The stream handed to a streaming body. Reads and anything else go to
    # the server's stream; writes are stripped, the held-back bytes written
    # out when the body closes the stream.
    class Stream
      def initialize(stream)
        @stream = stream
        @stripper = MarkerStripper.new
      end

      def write(chunk)
        @stream.write(@stripper.call(chunk.to_s))
        chunk.to_s.bytesize
      end

      def <<(chunk)
        write(chunk)
        self
      end

      def flush
        @stream.flush if @stream.respond_to?(:flush)
        self
      end

      def close_write
        finish
        @stream.close_write
      end

      def close
        finish
        @stream.close
      end

      def method_missing(name, ...)
        @stream.respond_to?(name) ? @stream.public_send(name, ...) : super
      end

      def respond_to_missing?(name, include_private = false)
        @stream.respond_to?(name) || super
      end

      private

      def finish
        rest = @stripper.finish
        @stream.write(rest) unless rest.empty?
      end
    end
  end
end
