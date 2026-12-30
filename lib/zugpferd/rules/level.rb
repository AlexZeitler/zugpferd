module Zugpferd
  module Rules
    Level = Data.define(:name)

    # What a broken rule means to the validator of a specification, as KoSIT's
    # validator configuration states it. A closed set.
    #
    # @!attribute [r] name
    #   @return [String] "fatal", "warning" or "information"
    class Level
      private_class_method :new, :[]

      # The validator rejects the invoice
      FATAL = new(name: "fatal")
      # The validator reports it and accepts the invoice
      WARNING = new(name: "warning")
      # The specification has set the rule aside, e.g. for a longer code list
      INFORMATION = new(name: "information")

      # @raise [NoMethodError] always
      def with(**)
        raise NoMethodError, "a level is FATAL, WARNING or INFORMATION and cannot be changed"
      end

      # @return [String] the name
      def to_s
        name
      end
    end
  end
end
