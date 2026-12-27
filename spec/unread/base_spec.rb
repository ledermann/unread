RSpec.describe Unread::Base do
  let!(:email) { Email.create! }
  let!(:reader) do
    wait
    Reader.create!(name: 'John')
  end

  describe '.acts_as_reader' do
    it 'creates a global read mark' do
      expect(reader.read_marks.count).to eq 1
      expect(reader.read_marks.global.count).to eq 1
    end

    it 'defines the association for ReadMark' do
      expect(reader.read_marks.first.reader).to eq reader
    end

    it 'deletes the read marks through the association' do
      expect { reader.read_marks.delete_all }.to change(ReadMark, :count).from(1).to(0)
    end

    it 'updates the loaded association' do
      reader.read_marks.load
      Email.mark_as_read! :all, for: reader

      expect(reader.read_marks).to include(reader.read_mark_global(Email))
    end

    it 'updates the loaded association if a subclass is also a reader' do
      subclass = stub_const('SubReader', Class.new(Reader))
      subclass.acts_as_reader
      sub_reader = subclass.create!
      sub_reader.read_marks.load
      Email.mark_as_read! :all, for: sub_reader

      expect(sub_reader.read_marks).to include(sub_reader.read_mark_global(Email))
    end

    it 'uses the primary key of the class if an abstract parent is also a reader' do
      parent = stub_const('AbstractReader', Class.new(ActiveRecord::Base) { self.abstract_class = true })
      parent.acts_as_reader
      concrete_class = stub_const('ConcreteReader', Class.new(parent))
      concrete_class.table_name = 'readers'
      concrete_class.primary_key = 'number'
      concrete_class.acts_as_reader

      concrete_reader = concrete_class.create!

      expect(concrete_reader.read_marks).to eq [concrete_reader.read_mark_global(Email)]
    end

    it 'starts a new reader with zero unread records' do
      expect(Email.unread_by(reader)).to be_empty
    end

    it 'memoizes read_mark_global' do
      expect do
        reader.read_mark_global(Email)
        reader.read_mark_global(Email)
      end.to perform_queries(1)
    end

    it 'adds only the public API to the reader' do
      expect(Reader).not_to respond_to(:join_read_marks_of_readable)
      expect(reader).not_to respond_to(:forget_memoized_read_mark_global, :setup_new_reader)
    end

    it 'is idempotent' do
      expect { 3.times { Reader.acts_as_reader } }.not_to(change(ReadMark, :reader_classes))
    end
  end

  describe '.acts_as_readable' do
    it 'defines the association' do
      expect(email.read_marks.count).to eq 0
    end

    it 'deletes the read marks through the association' do
      new_email = Email.create!(updated_at: 1.minute.from_now)
      new_email.mark_as_read! for: reader

      expect { new_email.read_marks.delete_all }.to change(ReadMark.single, :count).from(1).to(0)
    end

    it 'updates the loaded association' do
      emails = Array.new(2) { Email.create!(updated_at: 1.minute.from_now) }
      emails.each { |item| item.read_marks.load }

      expect { emails.first.mark_as_read! for: reader }.to change { emails.first.read_marks.size }.from(0).to(1)
      expect { Email.mark_as_read! emails, for: reader }.to change { emails.last.read_marks.size }.from(0).to(1)
    end

    it 'updates the loaded association with strict loading' do
      id = Email.create!(updated_at: 1.minute.from_now).id
      strict_email = Email.includes(:read_marks).strict_loading.find(id)

      expect { strict_email.mark_as_read! for: reader }.to change { strict_email.read_marks.size }.from(0).to(1)
    end

    it 'adds the class to ReadMark.readable_classes' do
      expect(ReadMark.readable_classes).to eq [Document]
    end

    it 'uses default options' do
      expect(Email.readable_options).to eq(on: :updated_at)
    end

    it 'adds only the public API to the readable' do
      expect(Email).not_to respond_to(
        :join_read_marks_of_reader, :mark_collection_as_read, :mark_collection_item_as_read,
        :reset_read_marks_for_user, :assert_reader, :readable_parent,
      )
    end

    it 'is idempotent' do
      expect { 3.times { Document.acts_as_readable } }.not_to(change(ReadMark, :readable_classes))
    end
  end
end
