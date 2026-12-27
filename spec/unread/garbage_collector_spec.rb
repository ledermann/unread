RSpec.describe Unread::GarbageCollector do
  subject(:garbage_collector) { described_class.new(Email) }

  let!(:reader) { Reader.create!(name: 'David') }
  let!(:email) do
    wait
    Email.create!
  end
  let!(:sti_email) do
    wait
    MultiLevelStiReadable.create!
  end

  before do
    Reader.create!(name: 'Matz')
    StiReader.create!
  end

  describe '#run!' do
    it 'deletes all single read marks' do
      email.mark_as_read! for: reader
      expect(Email.unread_by(reader)).to eq [sti_email]
      expect(reader.read_marks.single.count).to eq 1

      garbage_collector.run!

      expect(reader.reload.read_marks.single.count).to eq 0
      expect(Email.unread_by(reader)).to eq [sti_email]
    end

    it 'resets if all objects are read' do
      email.mark_as_read! for: reader
      sti_email.mark_as_read! for: reader
      expect(reader.read_marks.single.count).to eq 2

      garbage_collector.run!

      expect(reader.reload.read_marks.single.count).to eq 0
      expect(Email.unread_by(reader)).to be_empty
    end

    it 'cleans up all readers if there is more than one batch' do
      stub_const("#{described_class}::BATCH_SIZE", 1)
      readers = [reader, Reader.create!(name: 'Koichi')]
      ReadMark.global.update_all(timestamp: 1.day.ago)
      readers.each { |item| email.mark_as_read! for: item.reload }

      garbage_collector.run!

      expect(ReadMark.single.count).to eq 0
      expect(readers.map { |item| Email.unread_by(item.reload).to_a }).to all(eq([sti_email]))
    end

    it 'ignores objects without a timestamp' do
      allow(Document).to receive(:readable_options).and_return(on: :published_at)
      ReadMark.global.delete_all
      Array.new(2) { Email.create!(published_at: 2.days.ago) }.each { |item| item.mark_as_read! for: reader }
      unread_email = Email.create!(published_at: 1.day.ago)

      # email and sti_email have no published_at
      garbage_collector.run!

      expect(Email.unread_by(reader.reload)).to eq [unread_email]
    end

    it 'supports a string as column name if the read_scope joins another table' do
      joined_scope = Document.joins('INNER JOIN documents others ON others.uid = documents.uid')
      allow(Document).to receive_messages(readable_options: { on: 'updated_at' }, read_scope: joined_scope)
      email.mark_as_read! for: reader

      garbage_collector.run!

      expect(reader.reload.read_marks.single.count).to eq 0
      expect(Email.unread_by(reader)).to eq [sti_email]
    end

    it 'keeps read marks of other readables' do
      other_read_mark = reader.read_marks.create!(readable_type: 'Foo', readable_id: 42, timestamp: 5.years.ago)

      garbage_collector.run!

      expect(ReadMark).to exist(other_read_mark.id)
    end
  end
end
