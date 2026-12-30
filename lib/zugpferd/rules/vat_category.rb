require_relative "rule"

module Zugpferd
  module Rules
    VatCategory = Data.define(:code, :prefix, :rate_conditions, :rate_requirement, :exempt)

    # The rules of a VAT category code: its rate (x-05 to x-07), its exemption
    # reason (x-10) and one reason per rate (x-01). A closed set of the
    # categories; B (split payment) is for Italian invoices only and has none
    # of these rules.
    #
    # @!attribute [r] code
    #   @return [String] BT-151, e.g. "S"
    # @!attribute [r] prefix
    #   @return [String] the beginning of its rules, e.g. "BR-S"
    # @!attribute [r] rate_conditions
    #   @return [Array<Condition>] whether a rate fits
    # @!attribute [r] rate_requirement
    #   @return [String] what they require
    # @!attribute [r] exempt
    #   @return [Boolean] whether it has an exemption reason, or may have none
    class VatCategory
      private_class_method :new, :[]

      # Where a VAT category is given: the number of the rule on its rate, and
      # the business term of the rate
      Place = Data.define(:number, :business_term)

      LINE = Place.new(number: "05", business_term: "BT-152")
      ALLOWANCE = Place.new(number: "06", business_term: "BT-96")
      CHARGE = Place.new(number: "07", business_term: "BT-103")

      # Every place
      PLACES = [LINE, ALLOWANCE, CHARGE].freeze

      ZERO = Condition.new { |rate| !rate.nil? && rate.zero? }
      private_constant :ZERO

      def self.zero(code, prefix, exempt:)
        new(code: code, prefix: prefix, rate_conditions: [ZERO], rate_requirement: "a rate of 0", exempt: exempt)
      end
      private_class_method :zero

      STANDARD = new(code: "S", prefix: "BR-S", rate_requirement: "a rate above 0",
        rate_conditions: [Condition.new { |rate| !rate.nil? && rate.positive? }],
        exempt: false)
      ZERO_RATED = zero("Z", "BR-Z", exempt: false)
      EXEMPT = zero("E", "BR-E", exempt: true)
      REVERSE_CHARGE = zero("AE", "BR-AE", exempt: true)
      INTRA_COMMUNITY = zero("K", "BR-IC", exempt: true)
      EXPORT = zero("G", "BR-G", exempt: true)
      NOT_SUBJECT = new(code: "O", prefix: "BR-O", rate_requirement: "no rate",
        rate_conditions: [Condition.new(&:nil?)], exempt: true)
      # The UBL Schematron takes a rate of 0, the CII one does not
      CANARY_ISLANDS = new(code: "L", prefix: "BR-AF", rate_conditions: [
        Condition.new(syntaxes: [SyntaxBinding::UBL_2_1]) { |rate| !rate.nil? && !rate.negative? },
        Condition.new(syntaxes: [SyntaxBinding::CII_D16B]) { |rate| !rate.nil? && rate.positive? }
      ],
        rate_requirement: "a rate above 0, in UBL also 0", exempt: false)
      CEUTA_AND_MELILLA = new(code: "M", prefix: "BR-AG", rate_conditions: [Condition.new { |rate| !rate.nil? && !rate.negative? }],
        rate_requirement: "a rate of 0 or more", exempt: false)

      # Every category with rules of its own
      ALL = [
        STANDARD, ZERO_RATED, EXEMPT, REVERSE_CHARGE, INTRA_COMMUNITY, EXPORT, NOT_SUBJECT, CANARY_ISLANDS,
        CEUTA_AND_MELILLA
      ].freeze

      # @return [Array<Rule>] the rules of every category, on its rate at each
      #   place and on its exemption reason
      def self.rules
        ALL.flat_map { |category| [*PLACES.map { |place| category.rate_rule(place) }, category.exemption_rule] }
      end

      # @param code [String, nil]
      # @return [VatCategory, nil] nil for B and for a code that is none
      def self.for(code)
        ALL.find { |category| category.code == code.to_s.strip }
      end

      # @param places [Array<Place>] where the category is given; {PLACES} if
      #   it is not known
      # @return [Rule] the rule of its rate, for a BigDecimal or nil
      def rate_rule(*places)
        Rule.new(ids: places.map { |place| "#{prefix}-#{place.number}" },
          business_term: places.map(&:business_term).join("/"),
          requirement: "VAT category #{code} has #{rate_requirement}", conditions: rate_conditions)
      end

      # @return [Rule] the rule of its exemption reason, for an object with
      #   +exemption_reason+ and +exemption_reason_code+
      def exemption_rule
        Rule.new(ids: ["#{prefix}-10"], business_term: "BT-120/BT-121",
          requirement: "VAT category #{code} has #{exempt ? "an" : "no"} exemption reason") do |entry|
          exempt == !(entry.exemption_reason.nil? && entry.exemption_reason_code.nil?)
        end
      end

      # @return [Rule] the rule that the breakdown has one entry for the
      #   category and a rate, for the categories given with that rate
      def breakdown_rule
        Rule.new(ids: ["#{prefix}-01"], business_term: "BT-120/BT-121",
          requirement: "VAT category #{code} has one exemption reason per rate, as the VAT breakdown has one entry for it") do |categories|
          categories.uniq.size <= 1
        end
      end

      # @raise [NoMethodError] always, see {ALL}
      def with(**)
        raise NoMethodError, "a VAT category is one of Rules::VatCategory::ALL and cannot be changed"
      end
    end
  end
end
