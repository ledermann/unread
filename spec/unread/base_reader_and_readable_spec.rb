RSpec.describe Unread::Base do
  before do
    ReadMark.reader_classes = []
    ReadMark.readable_classes = []
  end

  shared_examples 'a reader that is also readable' do
    # Both readers have the same timestamp, so they are read for each other
    let!(:reader) do
      freeze_time
      reader_class.create!
    end
    let!(:other_reader) { reader_class.create! }
    let!(:read_user) { create_later(reader_class) }
    let!(:unread_user) { create_later(User) }

    before do
      define_model('Message') { acts_as_readable on: :created_at }
      read_user.mark_as_read! for: reader
    end

    it 'tracks the read status for each reader' do
      expect(User.unread_by(reader)).to eq [unread_user]
      expect(User.read_by(reader)).to include(read_user)
      expect(User.unread_by(other_reader)).to contain_exactly(read_user, unread_user)
      expect(read_user.unread?(reader)).to be false
    end

    it 'finds the readers of a record' do
      expect(reader_class.have_read(read_user)).to include(reader)
      expect(reader_class.have_not_read(read_user)).to include(other_reader)
      expect(reader.have_read?(read_user)).to be true
      expect(reader.have_read?(unread_user)).to be false
    end

    it 'loads the read status for a reader' do
      [User, reader_class].each do |klass|
        records = klass.with_read_marks_for(reader)

        expect(records.find(read_user.id).unread?(reader)).to be false
      end
      expect(User.with_read_marks_for(reader).find(unread_user.id).unread?(reader)).to be true
    end

    it 'loads the readers of another readable' do
      message = create_later(Message)
      message.mark_as_read! for: reader
      readers = reader_class.with_read_marks_for(message)

      expect(readers.find(reader.id).have_read?(message)).to be true
      expect(readers.find(other_reader.id).have_read?(message)).to be false
    end

    context 'when the scopes of both roles are combined' do
      let!(:unread_reader) { create_later(reader_class) }
      let!(:message) { create_later(Message) }

      before { message.mark_as_read! for: unread_reader }

      it 'combines the scopes of both roles' do
        expect(reader_class.unread_by(reader).have_read(message)).to eq [unread_reader]
        expect(reader_class.have_read(message).unread_by(reader)).to eq [unread_reader]
        expect(reader_class.have_not_read(message).read_by(reader)).to include(other_reader, read_user)

        records = reader_class.with_read_marks_for(reader).have_read(message)
        expect(records.map { |record| record.unread?(reader) }).to eq [true]
      end

      it 'combines with_read_marks_for with the scopes of the other role' do
        readers = reader_class.with_read_marks_for(message)

        expect(readers.unread_by(reader).find(unread_reader.id).have_read?(message)).to be true
        expect(readers.read_by(reader).find(read_user.id).have_read?(message)).to be false
        expect(readers.have_read(message)).to eq [unread_reader]
      end

      it 'keeps the read status of both roles apart' do
        [
          reader_class.with_read_marks_for(reader).with_read_marks_for(message),
          reader_class.with_read_marks_for(message).with_read_marks_for(reader),
        ].each do |records|
          expect(records.find(unread_reader.id).unread?(reader)).to be true
          expect(records.find(unread_reader.id).have_read?(message)).to be true
          expect(records.find(read_user.id).unread?(reader)).to be false
          expect(records.find(read_user.id).have_read?(message)).to be false
        end
      end
    end

    it 'cleans up the read marks' do
      User.cleanup_read_marks!

      expect(reader.read_marks_as_reader.single).to be_empty
      expect(User.unread_by(reader.reload)).to eq [unread_user]
    end

    it 'marks all records as read' do
      User.mark_as_read! :all, for: reader

      expect(User.unread_by(reader)).to be_empty
    end

    it 'adds a new read mark only to the role of read_marks' do
      unread_user.read_marks.load
      unread_user.mark_as_read! for: reader

      expect(unread_user.read_marks).to match_array(User.find(unread_user.id).read_marks)
      expect(unread_user.read_marks_as_readable.map(&:reader)).to eq [reader]
    end

    # Rails enables has_many_inversing in new apps
    context 'with has_many_inversing' do
      before { ReadMark.has_many_inversing = true }
      after { ReadMark.has_many_inversing = false }

      it 'keeps the reader and the readable of a read mark' do
        unread_user.mark_as_read! for: reader
        read_mark = ReadMark.includes(:reader, :readable).find_by!(readable: unread_user)

        expect(read_mark).to have_attributes(reader:, readable: unread_user)
        expect(read_mark).not_to be_changed
      end

      it 'saves the given reader and readable' do
        read_mark = ReadMark.create!(reader:, readable: unread_user, timestamp: Time.current)

        expect(read_mark.reload).to have_attributes(reader:, readable: unread_user)
      end

      it 'does not change a global read mark' do
        read_mark = ReadMark.global.includes(:reader, :readable).find_by!(reader:)

        expect { read_mark.save! }.not_to(change { read_mark.reload.readable_id })
      end

      it 'keeps the read marks of both roles apart' do
        reader.read_marks_as_readable.load
        unread_user.mark_as_read! for: reader

        expect(reader.read_marks_as_readable).to be_empty
      end
    end

    it 'starts with zero unread records if created through a relation' do
      new_reader = reader_class.where(subject: 'foo').create!

      expect(User.unread_by(new_reader)).to be_empty
    end

    it 'deletes the read marks of both roles with the record' do
      unread_user.mark_as_read! for: read_user
      expect(ReadMark.where(readable: read_user)).to exist
      expect(ReadMark.where(reader: read_user)).to exist

      read_user.destroy!

      expect(ReadMark.where(readable: read_user)).not_to exist
      expect(ReadMark.where(reader: read_user)).not_to exist
    end
  end

  context 'when acts_as_reader is called first' do
    let(:reader_class) { User }

    prepend_before do
      define_model('User') do
        acts_as_reader
        acts_as_readable on: :created_at
      end
    end

    it_behaves_like 'a reader that is also readable'
  end

  context 'when acts_as_readable is called first' do
    let(:reader_class) { User }

    prepend_before do
      define_model('User') do
        acts_as_readable on: :created_at
        acts_as_reader
      end
    end

    it_behaves_like 'a reader that is also readable'
  end

  context 'when only a subclass is a reader' do
    let(:reader_class) { Admin }

    prepend_before do
      define_model('User') { acts_as_readable on: :created_at }
      define_model('Admin', User) { acts_as_reader }
    end

    it_behaves_like 'a reader that is also readable'
  end
end
