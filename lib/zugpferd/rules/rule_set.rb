require_relative "values"
require_relative "../specification"

module Zugpferd
  module Rules
    Level = Data.define(:name)

    # What a broken rule means to the validator of a specification. A closed set.
    #
    # @!attribute [r] name
    #   @return [String] "fatal" or "warning"
    class Level
      private_class_method :new, :[]

      # The validator rejects the invoice
      FATAL = new(name: "fatal")
      # The validator reports it and accepts the invoice
      WARNING = new(name: "warning")

      # @raise [NoMethodError] always
      def with(**)
        raise NoMethodError, "a level is FATAL or WARNING and cannot be changed"
      end

      # @return [String] the name
      def to_s
        name
      end
    end

    RuleSet = Data.define(:levels)

    # What the rules mean for a {Specification}. A {Rule} says whether a value
    # breaks it, a {Condition} in which syntax, and the rule set how severe
    # that is: the same broken rule is fatal for one specification and a
    # warning for another.
    #
    # A rule is fatal unless the set says otherwise. This proof of concept has
    # one rule whose level differs; the levels KoSIT gives the others by BT-24
    # come with #112, generated from its scenarios.xml.
    #
    # @!attribute [r] levels
    #   @return [Hash{Rule => Level}] the rules that are not fatal
    class RuleSet
      private_class_method :new, :[]

      # XRechnung has the rule of Peppol, with the flag fatal
      XRECHNUNG = new(levels: {}.freeze)

      # EN 16931 and every other specification do not have it: it is reported,
      # as the values contradict each other, and does not block the invoice
      EN16931 = new(levels: {Values::LINE_PERIOD_START => Level::WARNING}.freeze)

      # @param specification [Specification, nil] nil for one zugpferd does not know
      # @return [RuleSet]
      def self.for(specification)
        xrechnung = [Specification::XRECHNUNG_3_0, Specification::XRECHNUNG_3_0_EXTENSION]
        xrechnung.include?(specification) ? XRECHNUNG : EN16931
      end

      # @param finding [Finding]
      # @return [Level]
      def level(finding)
        levels.fetch(finding.rule, Level::FATAL)
      end

      # @raise [NoMethodError] always
      def with(**)
        raise NoMethodError, "a rule set is one of a specification and cannot be changed"
      end
    end
  end
end
