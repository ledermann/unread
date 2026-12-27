# Two STI subclasses call acts_as_readable, but their base class does not
RSpec.describe Unread::Readable do
  let!(:reader) { Reader.create!(name: 'David') }
  let!(:other_reader) { Reader.create!(name: 'Matz') }
  let!(:article) { create_later(Article) }
  let!(:note) { create_later(Note) }

  before do
    article.mark_as_read! for: reader
    note.mark_as_read! for: reader
  end

  around do |example|
    readable_classes = ReadMark.readable_classes
    ReadMark.readable_classes = []
    example.run
  ensure
    ReadMark.readable_classes = readable_classes
  end

  prepend_before do
    post = Class.new(ActiveRecord::Base) do
      self.table_name = 'documents'
      self.primary_key = 'uid'
    end
    stub_const('Post', post)

    %w[Article Note].each do |name|
      stub_const(name, Class.new(Post)).acts_as_readable on: :created_at
    end
  end

  def create_later(klass)
    wait
    klass.create!
  end

  it 'marks a single object as read' do
    expect(article.unread?(reader)).to be false
    expect(article.unread?(other_reader)).to be true
    expect(Article.unread_by(reader)).to be_empty
    expect(Article.read_by(reader)).to eq [article]
  end

  it 'finds the readers of an object' do
    expect(reader.have_read?(article)).to be true
    expect(Reader.have_read(article)).to eq [reader]
    expect(Reader.have_not_read(article)).to eq [other_reader]
  end

  it 'marks all objects as read without changing the other subclass' do
    Article.mark_as_read! :all, for: reader

    expect(reader.read_marks.single.map(&:readable)).to eq [note]
    expect(Article.unread_by(reader)).to be_empty
    expect(Note.unread_by(reader)).to be_empty
  end

  it 'cleans up if all objects are read' do
    Article.cleanup_read_marks!

    expect(reader.read_marks.single.map(&:readable)).to eq [note]
    expect(Article.unread_by(reader.reload)).to be_empty
    expect(Note.unread_by(reader)).to be_empty
  end

  it 'cleans up read marks older than the oldest unread object' do
    unread_article = create_later(Article)

    Article.cleanup_read_marks!

    expect(reader.read_marks.single.map(&:readable)).to eq [note]
    expect(Article.unread_by(reader.reload)).to eq [unread_article]
  end

  it 'deletes the read marks with the object' do
    article.destroy!

    expect(reader.read_marks.single.map(&:readable)).to eq [note]
  end
end
