# Compares models from a reader by value. The model classes do not define
# ==, so two reads of the same XML give objects that are not equal; this
# compares their class and instance variables instead, recursively.
module ModelComparison
  # Asserts that +actual+ has the same class and values as +expected+,
  # leaving out the top-level attributes in +except+
  def assert_same_model(expected, actual, except: [], message: nil)
    assert_equal model_state(expected, except), model_state(actual, except), message
  end

  private

  def model_state(object, except = [])
    if object.is_a?(Array)
      object.map { |o| model_state(o) }
    elsif model_object?(object)
      names = object.instance_variables.map { |iv| iv.to_s.delete_prefix("@").to_sym } - except
      [object.class, names.sort.to_h { |name| [name, model_state(object.instance_variable_get(:"@#{name}"))] }]
    else
      object
    end
  end

  def model_object?(object)
    object.class.name.to_s.start_with?("Zugpferd::Model::")
  end
end
