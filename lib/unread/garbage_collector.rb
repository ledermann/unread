module Unread
  class GarbageCollector
    BATCH_SIZE = 1000

    def initialize(readable_class)
      @readable_class = Internal.readable_parent(readable_class)
    end
    attr_reader :readable_class

    def run!
      ReadMark.reader_classes.each do |reader_class|
        each_reader_to_cleanup(reader_class) do |reader|
          if (oldest_timestamp = oldest_unread_timestamp(reader))
            # There are unread items, so update the global read_mark for this reader to the oldest
            # unread item and delete older read_marks
            update_read_marks_for_user(reader, oldest_timestamp)
          else
            # There is no unread item, so delete all markers and move global timestamp
            readable_class.mark_as_read!(:all, for: reader)
          end
        end
      end
    end

    private

    # Not every reader needs a cleanup.
    # Look for those readers with more than one read mark
    def each_reader_to_cleanup(reader_class, &block)
      reader_ids = Internal
                   .read_marks_for(readable_class)
                   .where(reader_type: reader_class.base_class.name)
                   .group(:reader_id)
                   .having('COUNT(*) > 1')
                   .pluck(:reader_id)

      # Load the ids only once. As a subquery, the grouping would run again for each batch.
      # Ruby 3.3.0 cannot forward an anonymous block from within another block, so it has a name.
      reader_ids.each_slice(BATCH_SIZE) do |ids|
        reader_class.reader_scope.where(reader_class.primary_key => ids).each(&block)
      end
    end

    # With an index on the column, the database can stop at the first unread item.
    # MIN() would read all items that are newer than the global read mark.
    def oldest_unread_timestamp(reader)
      column = readable_class.readable_options[:on]

      readable_class
        .read_scope(reader)
        .unread_by(reader)
        .where.not(column => nil)
        .reorder(column => :asc)
        .pick(column)
    end

    def update_read_marks_for_user(reader, timestamp)
      ReadMark.transaction do
        # Delete markers OLDER than the given timestamp
        reader.read_marks_as_reader.merge(Internal.read_marks_for(readable_class)).single.older_than(timestamp).delete_all

        # Change the global timestamp for this reader
        read_mark = reader.read_mark_global(readable_class) ||
                    reader.read_marks_as_reader.build(readable_type: readable_class.name)
        read_mark.update!(timestamp: timestamp - 1.second)
      end
    end
  end
end
