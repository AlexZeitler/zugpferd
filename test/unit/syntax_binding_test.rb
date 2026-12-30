require "test_helper"

class SyntaxBindingTest < Minitest::Test
  Binding = Zugpferd::SyntaxBinding

  def test_the_bindings_are_a_closed_set
    assert_equal [Binding::UBL_2_1, Binding::CII_D16B], Binding::ALL
    assert_raises(NoMethodError) { Binding.new(name: "UBL", version: "2.3", roots: []) }
    assert_raises(NoMethodError) { Binding[name: "UBL", version: "2.3", roots: []] }
    assert_raises(NoMethodError) { Binding::UBL_2_1.with(version: "2.3") }
  end

  # A copy is the same binding, not the other one
  def test_a_copy_behaves_as_the_binding
    [Binding::UBL_2_1.dup, Marshal.load(Marshal.dump(Binding::UBL_2_1))].each do |copy|
      assert_instance_of Zugpferd::UBL::Reader, copy.reader
      assert_instance_of Zugpferd::Syntax::UBL::Serializer, copy.serializer
      assert_instance_of Zugpferd::Syntax::UBL::Limits, copy.limits
    end
  end

  def test_names_the_version
    assert_equal ["UBL 2.1", "CII D16B"], Binding::ALL.map(&:to_s)
  end
end
