module Unread
  # Helpers for the gem itself. They are not part of the public API.
  module Internal # :nodoc:
    module_function

    # The class that called acts_as_readable, also for STI subclasses
    def readable_parent(klass)
      klass.ancestors.find { |ancestor| ReadMark.readable_classes.include?(ancestor) }
    end

    # All read marks that belong to a class returned by readable_parent.
    #
    # A global read mark stores the name of this class. A single read mark stores its
    # polymorphic name, which is the base class if a STI subclass calls acts_as_readable.
    # Other subclasses can share this type, so select only the records of the given class.
    def read_marks_for(readable_class)
      read_marks = ReadMark.where(readable_type: readable_class.name)
      single_type = readable_class.polymorphic_name
      return read_marks if single_type == readable_class.name

      readable_ids = readable_class.unscoped.select(readable_class.primary_key)
      read_marks.or(ReadMark.where(readable_type: single_type, readable_id: readable_ids))
    end

    def assert_reader_class!
      raise 'There is no class using acts_as_reader.' if ReadMark.reader_classes.empty?
    end

    def reader?(object)
      ReadMark.reader_classes.any? { |klass| object.is_a?(klass) }
    end

    def assert_reader!(reader)
      assert_reader_class!

      raise ArgumentError, "Class #{reader.class.name} is not registered by acts_as_reader." unless reader?(reader)
      raise ArgumentError, 'The given reader has no id.' unless reader.id
    end

    def assert_readable!(readable)
      unless readable.respond_to?(:mark_as_read!)
        raise ArgumentError, "Class #{readable.class} is not registered by acts_as_readable."
      end

      raise ArgumentError, "The given #{readable.class} has no id." unless readable.id
    end
  end
end
