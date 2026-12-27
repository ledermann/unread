module ModelHelpers
  # Define a temporary model, by default on the documents table
  def define_model(name, parent = ActiveRecord::Base, &)
    model = Class.new(parent)
    if parent == ActiveRecord::Base
      model.table_name = 'documents'
      model.primary_key = 'uid'
    end
    stub_const(name, model)
    model.class_eval(&) if block_given?
  end

  def create_later(klass)
    wait
    klass.create!
  end
end
