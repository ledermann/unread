module Unread
  module Reader
    module Scopes
      # This class method may be overridden to restrict readers to a subset of records.
      # It must return self or an ActiveRecord::Relation
      def reader_scope
        self
      end

      def have_not_read(readable)
        join_read_marks_of_readable(readable).where(reader_table_alias => { id: nil })
      end

      def have_read(readable)
        join_read_marks_of_readable(readable).where.not(reader_table_alias => { id: nil })
      end

      def with_read_marks_for(readable)
        # If the class is also a readable, Readable::Scopes handles a reader as argument
        return super if defined?(super) && Internal.reader?(readable)

        join_read_marks_of_readable(readable).select(sanitize_sql_array([<<~SQL.squish, readable.class.name, readable.id]))
          #{quoted_table_name}.*,
          #{adapter_class.quote_table_name(reader_table_alias)}.id AS read_mark_id,
          ? AS read_mark_readable_type,
          ? AS read_mark_readable_id
        SQL
      end

      private

      # If the class is also a readable, Readable::Scopes joins the same table.
      # With a separate name, the scopes of both roles can be combined.
      def reader_table_alias
        Internal.readable_parent(self) ? 'reader_read_marks' : ReadMark.table_name
      end

      def join_read_marks_of_readable(readable)
        Internal.assert_readable!(readable)

        read_marks = adapter_class.quote_table_name(reader_table_alias)
        table = ReadMark.quoted_table_name
        table = "#{table} #{read_marks}" unless table == read_marks
        sql = <<~SQL.squish
          LEFT JOIN #{table}
                 ON #{read_marks}.readable_type IN (:readable_types)
                AND (#{read_marks}.readable_id  = :readable_id OR #{read_marks}.readable_id IS NULL)
                AND (#{read_marks}.readable_type = :global_type OR #{read_marks}.readable_id IS NOT NULL)
                AND #{read_marks}.reader_id     = #{quoted_table_name}.#{quoted_primary_key}
                AND #{read_marks}.reader_type   = :reader_type
                AND #{read_marks}.timestamp    >= :timestamp
        SQL

        # Global and single read marks have different types if a STI subclass calls acts_as_readable
        global_type = Internal.readable_parent(readable.class).name

        binds = {
          readable_types: [global_type, readable.class.polymorphic_name].uniq,
          global_type:,
          readable_id: readable.id,
          reader_type: base_class.name,
          timestamp: readable.public_send(readable.class.readable_options[:on]),
        }

        joins sanitize_sql_array([sql, binds])
      end
    end
  end
end
