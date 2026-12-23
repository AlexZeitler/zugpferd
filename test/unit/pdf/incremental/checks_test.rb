require "test_helper"
require "zugpferd/pdf"

# The list of checks is what the embedder promises, so it must be complete
# in itself and match what the guide tells users.
class ChecksTest < Minitest::Test
  CHECKS = Zugpferd::PDF::IncrementalEmbedder::CHECKS
  NOT_CHECKED = Zugpferd::PDF::IncrementalEmbedder::NOT_CHECKED
  GUIDE = File.read(File.expand_path("../../../../docs/guide/pdf-embedding.md", __dir__))

  def test_every_check_says_what_and_how_far
    CHECKS.each do |check|
      refute_empty check.rule
      refute_empty check.scope, check.rule
      assert_includes %i[always declare_pdfa], check.applies, check.rule
      assert_match(/\A6(\.\d+)+\z/, check.clause, check.rule) if check.clause
    end
  end

  def test_a_problem_ends_with_its_clause
    check = Zugpferd::PDF::Incremental::Checks::FONTS

    assert_equal "object 5: font X is not embedded (ISO 19005-3, 6.2.11.4.1)", check.problem("object 5", "font X is not embedded")
  end

  def test_a_problem_without_a_clause_cites_none
    check = Zugpferd::PDF::Incremental::Checks::INFO_DATES

    assert_equal "Info /ModDate: no date", check.problem("Info /ModDate", "no date")
  end

  def test_the_guide_lists_every_check_and_what_is_not_checked
    CHECKS.each do |check|
      assert_includes GUIDE, check.rule, "the guide must list the check"
      assert_includes GUIDE, check.scope, "the guide must give the check's scope"
      assert_includes GUIDE, check.clause, "the guide must give the check's clause" if check.clause
    end
    NOT_CHECKED.each { |item| assert_includes GUIDE, item, "the guide must say this is not checked" }
  end
end
