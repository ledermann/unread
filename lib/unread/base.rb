module Unread
  module Base
    def acts_as_reader
      return if ReadMark.reader_classes.include?(self)

      add_read_marks_association(:reader)

      after_create :setup_new_reader

      ReadMark.reader_classes << self

      include Reader::InstanceMethods
      extend Reader::Scopes
    end

    def acts_as_readable(options = {})
      return if ReadMark.readable_classes.include?(self)

      class_attribute :readable_options, default: options.reverse_merge(on: :updated_at)

      add_read_marks_association(:readable)

      ReadMark.readable_classes << self

      include Readable::InstanceMethods
      extend Readable::ClassMethods
      extend Readable::Scopes
    end

    private

    # A class can be reader and readable, so each role needs its own association.
    # The role that is declared first uses read_marks, the other role a separate one.
    # Both are available as read_marks_as_reader and read_marks_as_readable.
    def add_read_marks_association(role)
      name = :"read_marks_as_#{role}"
      options = { class_name: 'ReadMark', as: role, dependent: :delete_all, inverse_of: role }

      # If a parent class already has the same role, declare the association again:
      # The class can have another primary key than its (abstract) parent.
      existing = reflect_on_association(:read_marks)
      if existing && existing.options[:as] != role
        has_many name, **options
      else
        has_many :read_marks, **options
        alias_method name, :read_marks
      end
    end
  end
end
