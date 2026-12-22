# frozen_string_literal: true

require "pathname"

module Metanorma
  module Core
    # Bridge the established converter #convert signature to the document
    # model's HTML renderer. It deliberately does not impersonate IsoDoc's
    # metadata/xref initialization: the presentation model already owns labels.
    #
    # The collection rendering surface (metanorma/metanorma#1763):
    # Metanorma::Collection reads i18n, metadata, docid, xref and
    # Liquid-population helpers off the converter (docid_prefix, info,
    # meta, parse, populate_template, ns, to_xml, xref_init, i18n, ...).
    # Those are the shared IsoDoc::Convert helpers, not HTML generation;
    # an internal IsoDoc presentation converter, initialised the way
    # Metanorma::Core::Isodoc.init initialises a converter, supplies them.
    # The document HTML engine itself only renders.
    class DocumentHtmlConverter
      # Options a renderer resolver proc may receive. Everything else
      # (lang, script, localdir...) goes to the renderer's own call only.
      RESOLVER_OPTIONS = %i[theme].freeze

      attr_reader :flavor, :options

      def initialize(flavor)
        @flavor = flavor
        @options = {}
      end

      def configure(**options)
        @options.merge!(options.reject { |_key, value| value.nil? })
        @isodoc_helper = nil
        self
      end

      def convert(input_filename, file = nil, debug = false,
                  output_filename = nil)
        xml = file || File.read(input_filename, encoding: "UTF-8")
        document = parse_document(xml)
        renderer = Flavors.renderer_for(
          document, format: :html, flavor: flavor,
                    **options.slice(*RESOLVER_OPTIONS)
        )
        unless renderer
          raise ArgumentError,
                "No document HTML renderer registered for #{flavor}"
        end

        html = renderer.new.generate_full_document(
          document, **render_options(document)
        )
        return html if debug

        output_filename ||= Pathname.new(input_filename).sub_ext("")
          .sub(/\.presentation$/, "").to_s + ".html"
        File.write(output_filename, html, encoding: "UTF-8")
        html
      end

      # --- the collection rendering surface (metanorma/metanorma#1763) ---

      def docid_prefix(prefix, docid)
        isodoc_helper.docid_prefix(prefix, docid)
      end

      def ns(xpath)
        isodoc_helper.ns(xpath)
      end

      def to_xml(node)
        isodoc_helper.to_xml(node)
      end

      def info(isoxml, out)
        isodoc_helper.info(isoxml, out)
      end

      def meta
        isodoc_helper.meta
      end

      def parse(node, out)
        isodoc_helper.parse(node, out)
      end

      def populate_template(docxml, format = nil)
        isodoc_helper.populate_template(docxml, format)
      end

      # The collection passes itself as the xref host; the helpers live on
      # the isodoc side, so hand it the helper instead.
      def xref_init(lang, script, klass, i18n, options = {})
        host = klass.equal?(self) ? isodoc_helper : klass
        isodoc_helper.xref_init(lang, script, host, i18n, options)
      end

      def xrefs
        isodoc_helper.xrefs
      end

      def i18n
        isodoc_helper.i18n
      end

      def i18n_init(lang, script, locale, i18nyaml = nil)
        isodoc_helper.i18n_init(lang, script, locale, i18nyaml)
      end

      def metadata_init(lang, script, locale, i18n)
        isodoc_helper.metadata_init(lang, script, locale, i18n)
      end

      def init_i18n(**options)
        isodoc_helper.init_i18n(**options)
      end

      private

      # The shared IsoDoc helpers behind the collection surface: built and
      # initialised the way Metanorma::Core::Isodoc.init initialises a
      # converter.
      def isodoc_helper
        @isodoc_helper ||= build_isodoc_helper
      end

      def build_isodoc_helper
        require_relative "../../isodoc/presentation_xml_convert"
        helper = IsoDoc::PresentationXMLConvert.new({})
        lang = options[:lang] || "en"
        script = options[:script] || "Latn"
        locale = options[:locale]
        i18nyaml = options[:i18nyaml]
        helper.init_i18n(language: lang, script: script, locale: locale,
                         i18nyaml: i18nyaml)
        i18n = helper.i18n_init(lang, script, locale, i18nyaml)
        helper.metadata_init(lang, script, locale, i18n)
        helper.meta.localdir = options[:localdir] if options[:localdir]
        helper.xref_init(lang, script, nil, i18n, {})
        helper.xrefs.klass.meta = helper.meta
        helper.xrefs.klass.localdir = options[:localdir] if options[:localdir]
        helper
      end

      # A taste has no renderer of its own: its base flavor's renderer
      # serves it, and a base renderer may pin its own theme without asking
      # which taste the document is (metanorma-iso's does). The flavor table
      # is what tells tastes apart, so it hands the taste's theme to the
      # renderer. A theme the caller chose always wins.
      def render_options(document)
        return options if options.key?(:theme)

        theme = taste_theme(document)
        theme ? options.merge(theme: theme) : options
      end

      def taste_theme(document)
        taste = Flavors.flavor_for(document)
        return nil unless taste_theme_available?(taste)

        Metanorma::Html::Theme.load(taste.name.to_s)
      rescue ArgumentError => e
        # The taste's theme may extend a parent from a consumer-declared
        # flavor gem that is not installed (oiml-cs extends oiml): render
        # with the renderer's own theme rather than abort the conversion.
        warn_theme_fallback(taste, e)
      end

      def taste_theme_available?(entry)
        entry&.taste? && defined?(Metanorma::Html::Theme) &&
          Metanorma::Html::Theme.available_theme_names
            .include?(entry.name.to_s)
      end

      def warn_theme_fallback(taste, error)
        warn "metanorma: HTML theme for taste #{taste.name} not loaded " \
             "(#{error.message}); the #{taste.base_flavor} renderer's own " \
             "theme is used"
        nil
      end

      def parse_document(xml)
        model = Flavors.model_root_class_for(flavor)
        unless model && model.respond_to?(:from_xml)
          raise ArgumentError,
                "No XML document model registered for #{flavor}"
        end
        model.from_xml(xml.respond_to?(:to_xml) ? xml.to_xml : xml)
      end
    end
  end
end
