# frozen_string_literal: true

require_relative 'annotator'

module Autochthon
  # Removes the Annotator's markers from a stream of chunks, keeping the text
  # they wrap. Works on bytes, so it handles any body (text in any encoding
  # or binary data) chunk by chunk, holding back only the few bytes at the
  # end of a chunk that may begin a marker split across chunks.
  #
  # An opening marker is OPEN, at least one id digit and SEPARATOR: no
  # shorter byte run is taken for one. A CLOSE is removed only while a
  # marker it can close is open, so binary data that happens to contain
  # CLOSE's three bytes is passed through unchanged.
  #
  #   stripper = MarkerStripper.new
  #   chunks.map { |chunk| stripper.call(chunk) } << stripper.finish
  class MarkerStripper
    OPEN      = Annotator::OPEN.b
    SEPARATOR = Annotator::SEPARATOR.b
    CLOSE     = Annotator::CLOSE.b
    DIGIT     = Regexp.union(Annotator::DIGITS.map(&:b))

    MARKER = /#{OPEN}#{DIGIT}+#{SEPARATOR}|#{CLOSE}/no
    # The end of a chunk that may begin a marker: OPEN and some id digits,
    # then (or alone) the first one or two bytes of a marker character.
    PARTIAL = /(?:#{OPEN}#{DIGIT}*)?(?:\xE2[\x80\x81]?)?\z/no
    # An id never needs this many bytes; a longer run is not a marker.
    MAX_PARTIAL = 256

    # Every marker in a whole text (HTML, not binary data), an unmatched
    # CLOSE included: a translation can open before a <script> and close in it.
    TEXT_MARKER = Regexp.union(/#{Annotator::OPEN}[#{Annotator::DIGITS.join}]+#{Annotator::SEPARATOR}/o,
                               Annotator::CLOSE)

    # The text with every marker removed.
    def self.strip(text)
      text.gsub(TEXT_MARKER, '')
    end

    def initialize
      @pending = ''.b
      @depth = 0
    end

    # The chunk with its markers removed, in the chunk's encoding. It may
    # end short, the rest coming with the next call or #finish.
    def call(chunk)
      bytes = @pending + chunk.b
      split = bytes.index(PARTIAL)
      split = bytes.bytesize if bytes.bytesize - split > MAX_PARTIAL
      @pending = bytes.byteslice(split..)
      strip_bytes(bytes.byteslice(0, split)).force_encoding(chunk.encoding)
    end

    # The bytes held back at the end of the stream (never a whole marker).
    def finish
      rest = @pending
      @pending = ''.b
      rest
    end

    private

    def strip_bytes(bytes)
      bytes.gsub(MARKER) do |marker|
        if marker != CLOSE
          @depth += 1
          ''
        elsif @depth.positive?
          @depth -= 1
          ''
        else
          marker
        end
      end
    end
  end
end
