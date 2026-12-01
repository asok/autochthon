# frozen_string_literal: true

require_relative 'annotator'

module Autochthon
  # Prepended to ActionMailer::Base (see Engine): a mailer renders its mail
  # (subject, parts, layouts, cached fragments) with annotation suspended, so
  # mail sent during an edit-mode request carries no markers. Mail has no
  # editor to decode them, and its own fragment cache (the mailer's
  # perform_caching) only ever holds clean fragments.
  #
  # Chosen over stripping markers at delivery, which would have to rewrite
  # every header and MIME part (attachments included) after encoding, and
  # would miss mail that is rendered but not delivered (previews, #to_s).
  # Text translated in the request and passed to the mailer as an argument
  # is still annotated (see the README's trade-off).
  module UnannotatedMail
    def process(...)
      Annotator.annotating(nil) { super }
    end

    # Prepended to ActionMailer::MessageDelivery: delivering runs the
    # mailer's before/after_deliver callbacks, interceptors and observers,
    # which may translate too.
    module Delivery
      def deliver_now(...)
        Annotator.annotating(nil) { super }
      end

      def deliver_now!(...)
        Annotator.annotating(nil) { super }
      end
    end
  end
end
