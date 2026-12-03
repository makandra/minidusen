describe Minidusen::Parser, 'query syntax' do

  def token_tuples(query)
    query.map { |token| [token.field, token.value, token.exclude?, token.phrase?] }
  end

  describe '.parse' do

    ParserSyntaxExamples::GROUPS.each do |group, examples|
      describe "(#{group})" do
        examples.each do |input, expected_tokens|
          it "parses #{input.inspect}" do
            expect(token_tuples(Minidusen::Parser.parse(input))).to eq(expected_tokens)
          end
        end
      end
    end

    describe 'with queries that do not follow the documented syntax' do

      before do
        User.create!(name: 'Foo Bar', city: 'Foohausen', email: 'foo@bar.com')
        Recipe.create!(name: 'Foo Bar', category: Recipe::Category.create!(name: 'Foo'))
      end

      ParserSyntaxExamples::MALFORMED_QUERIES.each do |input|
        it "parses and searches #{input.inspect} without raising an error" do
          expect(Minidusen::Parser.parse(input)).to be_a(Minidusen::Query)
          expect { search_all_models(input) }.not_to raise_error
        end
      end

    end

    describe 'with input that is not a String' do

      [1, 1.5, :foo, Object].each do |input|
        it "raises CannotParse for #{input.inspect}" do
          expect { Minidusen::Parser.parse(input) }.to raise_error(Minidusen::Parser::CannotParse, "Cannot parse #{input.inspect}")
        end
      end

      it 'raises CannotParse for a Hash' do
        expect { Minidusen::Parser.parse({ 'a' => 'b' }) }.to raise_error(Minidusen::Parser::CannotParse)
      end

      it 'returns a given Query unchanged' do
        query = Minidusen::Query.new
        expect(Minidusen::Parser.parse(query)).to equal(query)
      end

      it 'returns an empty query for nil' do
        expect(token_tuples(Minidusen::Parser.parse(nil))).to eq([])
      end

      it 'returns an empty query for an empty Array' do
        expect(token_tuples(Minidusen::Parser.parse([]))).to eq([])
      end

      it 'turns each String in an Array into an included, non-phrase text token without parsing its syntax' do
        query = Minidusen::Parser.parse(['-foo', 'a:b', '"x y"', ' ', 'two words'])
        expect(token_tuples(query)).to eq([
          ['text', '-foo', false, false],
          ['text', 'a:b', false, false],
          ['text', '"x y"', false, false],
          ['text', ' ', false, false],
          ['text', 'two words', false, false],
        ])
      end

      [1, nil, :b].each do |element|
        it "raises CannotParse for an Array containing #{element.inspect}" do
          expect { Minidusen::Parser.parse(['a', element]) }.to raise_error(Minidusen::Parser::CannotParse, "Cannot parse an array of #{element.class}")
        end
      end

    end

    describe 'with encodings' do

      it 'removes invalid UTF-8 bytes before parsing, which may join adjacent characters' do
        input = "a\xFFb x:\xFFy word\xFF".dup.force_encoding('UTF-8')
        expect(token_tuples(Minidusen::Parser.parse(input))).to eq([
          ['x', 'y', false, false],
          ['text', 'ab', false, false],
          ['text', 'word', false, false],
        ])
      end

      it 'removes null characters before parsing, which may join adjacent characters' do
        expect(token_tuples(Minidusen::Parser.parse("a\0b x:\0y \0"))).to eq([
          ['x', 'y', false, false],
          ['text', 'ab', false, false],
        ])
        expect(token_tuples(Minidusen::Parser.parse(["a\0b"]))).to eq([
          ['text', 'ab', false, false],
        ])
      end

      it 'removes invalid UTF-8 bytes from the strings of an array' do
        input = ["a\xFFb".dup.force_encoding('UTF-8'), "\xFF".dup.force_encoding('UTF-8')]
        expect(token_tuples(Minidusen::Parser.parse(input))).to eq([
          ['text', 'ab', false, false],
        ])
      end

      it 'removes non-ASCII bytes from a binary String' do
        input = "a\xFFb c:\xFF".b
        expect(token_tuples(Minidusen::Parser.parse(input))).to eq([
          ['text', 'ab', false, false],
          ['text', 'c:', false, false],
        ])
      end

      it 'converts Strings in other encodings to UTF-8' do
        ['ISO-8859-1', 'UTF-16LE'].each do |encoding|
          query = Minidusen::Parser.parse('Ärger a:ö "x y"'.encode(encoding))
          expect(token_tuples(query)).to eq([
            ['a', 'ö', false, false],
            ['text', 'Ärger', false, false],
            ['text', 'x y', false, true],
          ])
          expect(query.map { |token| token.value.encoding }.uniq).to eq([Encoding::UTF_8])
          expect(query.map { |token| token.field.encoding }.uniq).to eq([Encoding::UTF_8])
        end
      end

    end

    it 'does not change the given String' do
      input = 'a:"b"c:d foo -bar'
      Minidusen::Parser.parse(input)
      expect(input).to eq('a:"b"c:d foo -bar')
    end

    it 'parses a frozen String' do
      expect(token_tuples(Minidusen::Parser.parse('a:b foo'.freeze))).to eq([
        ['a', 'b', false, false],
        ['text', 'foo', false, false],
      ])
    end

  end

  describe 'examples from the README' do

    let :recording_filter_class do
      Class.new do
        include Minidusen::Filter

        # Scopes are arrays that record every call to a filter
        filter(:text) { |scope, phrases| scope + [[:text, phrases]] }
        filter(:filetype) { |scope, filetype| scope + [[:filetype, filetype]] }
        filter(:email) { |scope, email| scope + [[:email, email]] }
      end
    end

    def recorded_filter_calls(query)
      recording_filter_class.new.filter([], query)
    end

    def condensed_tuples(query)
      condensed = Minidusen::Parser.parse(query).condensed
      condensed.map { |token| [token.field, token.value, token.exclude?] }
    end

    it 'passes a single word to the text filter' do
      expect(recorded_filter_calls('foo')).to eq([[:text, ['foo']]])
    end

    it 'passes multiple words to the text filter, which must match all of them' do
      expect(recorded_filter_calls('foo bar')).to eq([[:text, ['foo', 'bar']]])
    end

    it 'passes a phrase in double quotes as a single text value' do
      expect(recorded_filter_calls('"foo bar"')).to eq([[:text, ['foo bar']]])
    end

    it 'passes words and phrases in order (where_like example)' do
      expect(recorded_filter_calls('foo "bar baz" bam')).to eq([[:text, ['foo', 'bar baz', 'bam']]])
    end

    it 'passes a qualified field to its filter' do
      expect(recorded_filter_calls('filetype:pdf')).to eq([[:filetype, 'pdf']])
      expect(recorded_filter_calls('email:foo@bar.com')).to eq([[:email, 'foo@bar.com']])
    end

    it 'applies field filters before the text filter' do
      expect(recorded_filter_calls('foo filetype:pdf "a b"')).to eq([[:filetype, 'pdf'], [:text, ['foo', 'a b']]])
    end

    it 'separates excluded words, phrases and fields from included ones' do
      expect(condensed_tuples('-bar')).to eq([['text', ['bar'], true]])
      expect(condensed_tuples('foo -bar -"baz bam"')).to eq([
        ['text', ['foo'], false],
        ['text', ['bar', 'baz bam'], true],
      ])
    end

    it 'parses the combined example' do
      query = 'some words "a phrase" filetype:pdf -excluded -"excluded  phrase" -filetype:pdf'
      expect(condensed_tuples(query)).to eq([
        ['filetype', 'pdf', false],
        ['filetype', 'pdf', true],
        ['text', ['some', 'words', 'a phrase'], false],
        ['text', ['excluded', 'excluded  phrase'], true],
      ])
    end

    it 'does not treat single quotes as phrase delimiters' do
      expect(condensed_tuples("'a phrase' -'excluded phrase'")).to eq([
        ['text', ["'a", "phrase'", "phrase'"], false],
        ['text', ["'excluded"], true],
      ])
    end

    it 'treats a word with a colon as a field, unless it is quoted (caveat)' do
      expect(token_tuples(Minidusen::Parser.parse('deploy:rollback'))).to eq([['deploy', 'rollback', false, false]])
      expect(token_tuples(Minidusen::Parser.parse('"deploy:rollback"'))).to eq([['text', 'deploy:rollback', false, true]])
    end

    it 'finds no records for an unknown field (caveat)' do
      User.create!(name: 'deploy:rollback')
      expect(UserFilter.new.filter(User, 'deploy:rollback').to_a).to eq([])
      expect(UserFilter.new.filter(User, '"deploy:rollback"').map(&:name)).to eq(['deploy:rollback'])
    end

  end

end
