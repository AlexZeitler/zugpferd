require "test_helper"
require "zugpferd/validation/mustang_validator"

class MustangValidatorTest < Minitest::Test
  def report(pdf:, xml: "valid", overall: "valid")
    <<~XML
      <validation filename="invoice.pdf">
        <pdf>ValidationResult [flavour=3b]<summary status="#{pdf}"/></pdf>
        <xml><summary status="#{xml}"/></xml>
        <summary status="#{overall}"/>
      </validation>
    XML
  end

  def test_valid_when_every_part_is_valid
    assert Zugpferd::Validation::MustangValidator.valid_output?(report(pdf: "valid"))
  end

  # Mustang 2.22 reports an invalid PDF/A this way and still exits 0.
  def test_invalid_when_the_pdf_part_is_invalid
    refute Zugpferd::Validation::MustangValidator.valid_output?(report(pdf: "invalid"))
  end

  def test_invalid_when_the_xml_part_is_invalid
    refute Zugpferd::Validation::MustangValidator.valid_output?(report(pdf: "valid", xml: "invalid", overall: "invalid"))
  end

  def test_invalid_without_a_report
    refute Zugpferd::Validation::MustangValidator.valid_output?("Exception in thread main")
  end
end
