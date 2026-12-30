require_relative "rules/amounts"
require_relative "rules/category_amount"
require_relative "rules/code_list"
require_relative "rules/document_check"
require_relative "rules/mandatory"
require_relative "rules/rule_set"
require_relative "rules/values"
require_relative "rules/vat_category"

module Zugpferd
  # Rules of EN 16931 as pure functions: a value goes in, a {Finding} or nil
  # comes out. A rule raises nothing and knows neither who asks nor why:
  #
  # - the {Builder} asks where a value is given, and raises
  # - the converters ask about the document they write, and report
  # - an application may ask about an invoice it received, see {.check}
  #
  # {Mandatory}, {Amounts}, {Values}, {VatCategory} and {CodeList} hold them, as
  # the CEN Schematrons test them. They do not replace those: a document
  # without a finding may still be invalid, only the validator can tell.
  module Rules
    # @example An invoice someone else wrote
    #   reading = Zugpferd::Reader.read(xml)
    #   Zugpferd::Rules.check(reading.to_document, reading.syntax)
    #
    # @param document [Document]
    # @param syntax [SyntaxBinding] the code lists of UBL and CII differ
    # @return [Array<Finding>] one per place a value is written at, each with
    #   its level for the specification the document names (BT-24)
    def self.check(document, syntax)
      rule_set = RuleSet.for(Specification.for(document.customization_id))
      check = DocumentCheck.new(syntax, rule_set)
      check.document(document)
      check.findings
    end
  end
end
