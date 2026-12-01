# frozen_string_literal: true

require 'i18n'

module Autochthon
  # Annotates the String results of I18n.t during one edit-mode request: each
  # is wrapped in invisible zero-width markers carrying a short id, and the
  # annotator remembers which key and locale each id stands for (its table).
  #
  # Markers survive anywhere text goes (attributes, <title>, JSON), where
  # <span> wrappers would break the page. public/editor.js decodes them.
  class Annotator
    OPEN      = "\u2063" # INVISIBLE SEPARATOR
    SEPARATOR = "\u2062" # INVISIBLE TIMES
    CLOSE     = "\u2064" # INVISIBLE PLUS
    DIGITS    = ["\u200B", "\u200C"].freeze # ZERO WIDTH SPACE = 0, ZERO WIDTH NON-JOINER = 1

    STORAGE_KEY = :autochthon_annotator

    # OPEN, the id in binary, SEPARATOR, the text, CLOSE.
    def self.wrap(id, text)
      "#{OPEN}#{id.to_s(2).tr('01', DIGITS.join)}#{SEPARATOR}#{text}#{CLOSE}"
    end

    # The annotator of the current request, if any. Thread#[] is
    # fiber-local, so concurrent requests (threads or fibers) stay apart and
    # threads spawned during a request do not inherit its annotator.
    def self.current
      Thread.current[STORAGE_KEY]
    end

    # Annotates every I18n.t call made in the block with the given annotator.
    def self.annotating(annotator)
      previous = Thread.current[STORAGE_KEY]
      Thread.current[STORAGE_KEY] = annotator
      yield
    ensure
      Thread.current[STORAGE_KEY] = previous
    end

    # Whether the full key matches one of Autochthon.unannotated_keys.
    def self.unannotated?(full_key)
      Autochthon.unannotated_keys.any? { |pattern| File.fnmatch?(pattern, full_key) }
    end

    def initialize
      @ids = {}
    end

    # id (String) => {key:, locale:}
    def table
      @ids.each_with_object({}) do |((key, locale), id), out|
        out[id.to_s] = {key: key, locale: locale}
      end
    end

    def annotate(text, key:, locale:)
      id = @ids[[key, locale]] ||= @ids.size + 1
      wrapped = self.class.wrap(id, text)
      text.respond_to?(:html_safe?) && text.html_safe? ? wrapped.html_safe : wrapped
    end

    # Prepended to I18n's singleton class, so every I18n.t / I18n.translate
    # call (Rails' view helper included) goes through the current annotator.
    module I18nHook
      def translate(key = nil, **options)
        result = super
        annotator = Autochthon::Annotator.current
        return result unless annotator && result.is_a?(String) && (key.is_a?(String) || key.is_a?(Symbol))

        locale = options[:locale] || self.locale
        lookup = options.slice(:scope, :separator)
        # Recorded in the default separator's form, the one the API takes.
        full_key = normalize_keys(nil, key, lookup[:scope], lookup[:separator]).join(default_separator)
        return result if Autochthon::Annotator.unannotated?(full_key)
        # Only text stored under the key as a String can be saved back to it.
        # Not a result that came from a default:, nor one a stored proc,
        # plural Hash or Symbol link produced; saving it would replace those.
        return result unless exists?(key, locale, **lookup) && stored(key, locale, lookup).is_a?(String)

        annotator.annotate(result, key: full_key, locale: locale.to_s)
      end

      # The value stored under the key, unresolved, or a MissingTranslation.
      # Asks the backend directly, so the lookup is not annotated itself.
      def stored(key, locale, lookup)
        catch(:exception) { backend.translate(locale, key, **lookup, resolve: false) }
      end

      # I18n aliases t to the original translate, so alias it again here.
      def t(...)
        translate(...)
      end
    end
  end
end

I18n.singleton_class.prepend(Autochthon::Annotator::I18nHook)
