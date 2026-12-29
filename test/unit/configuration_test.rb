require "test_helper"

class ConfigurationTest < Minitest::Test
  def teardown
    Zugpferd.reset_configuration!
  end

  def test_lists_every_setting
    assert_equal [:zugferd_ps_path], Zugpferd::Configuration.members
  end

  # The builder is written by hand, so this keeps it in step with the members.
  def test_builder_has_a_reader_and_a_setter_for_every_setting
    builder = Zugpferd::Configuration::Builder.new(Zugpferd.configuration)

    Zugpferd::Configuration.members.each do |member|
      assert_respond_to builder, member
      assert_respond_to builder, :"#{member}="
    end
  end

  def test_has_no_zugferd_ps_path_by_default
    assert_nil Zugpferd.configuration.zugferd_ps_path
  end

  def test_configure_sets_what_the_block_sets
    Zugpferd.configure { |config| config.zugferd_ps_path = "/opt/zugferd/zugferd.ps" }

    assert_equal "/opt/zugferd/zugferd.ps", Zugpferd.configuration.zugferd_ps_path
  end

  def test_configure_keeps_what_the_block_does_not_set
    Zugpferd.configure { |config| config.zugferd_ps_path = "/opt/zugferd/zugferd.ps" }
    Zugpferd.configure { |config| config }

    assert_equal "/opt/zugferd/zugferd.ps", Zugpferd.configuration.zugferd_ps_path
  end

  def test_rejects_an_unknown_setting
    assert_raises(NoMethodError) do
      Zugpferd.configure { |config| config.zugferd_ps_pth = "/opt/zugferd/zugferd.ps" }
    end
    assert_nil Zugpferd.configuration.zugferd_ps_path
  end

  # Threads that read it never see a half-made change.
  def test_is_immutable
    Zugpferd.configure { |config| config.zugferd_ps_path = "/opt/zugferd/zugferd.ps" }

    assert Zugpferd.configuration.frozen?
    refute_respond_to Zugpferd.configuration, :zugferd_ps_path=
  end

  def test_reset_configuration_goes_back_to_the_defaults
    Zugpferd.configure { |config| config.zugferd_ps_path = "/opt/zugferd/zugferd.ps" }
    Zugpferd.reset_configuration!

    assert_nil Zugpferd.configuration.zugferd_ps_path
  end
end
