describe Minidusen, 'query size' do

  def token_values(query)
    query.map(&:value)
  end

  it 'allows queries of up to 128 characters by default' do
    expect(Minidusen.max_query_size).to eq(128)
    expect(Minidusen.on_query_size_exceeded).to eq(:truncate)
    expect(Minidusen::Parser.parse('a' * 128).size).to eq(1)
  end

  it 'counts characters, not bytes' do
    expect(token_values(Minidusen::Parser.parse('ä' * 128))).to eq(['ä' * 128])
  end

  describe 'with on_query_size_exceeded = :error' do

    around do |example|
      with_minidusen_settings(on_query_size_exceeded: :error) { example.run }
    end

    it 'raises Minidusen::QuerySizeExceeded for a longer query' do
      expect { Minidusen::Parser.parse('a ' * 64 + 'b') }.to raise_error(Minidusen::QuerySizeExceeded, 'Query has 129 characters, but Minidusen.max_query_size is 128')
    end

    it 'counts the strings of an array together, as if separated by spaces' do
      expect(Minidusen::Parser.parse(['a' * 64, 'b' * 63]).size).to eq(2)
      expect { Minidusen::Parser.parse(['a' * 64, 'b' * 64]) }.to raise_error(Minidusen::QuerySizeExceeded, 'Query has 129 characters, but Minidusen.max_query_size is 128')
    end

    it 'allows no more words in an array than in a query string' do
      expect(Minidusen::Parser.parse(['a'] * 64).size).to eq(64)
      expect { Minidusen::Parser.parse(['a'] * 65) }.to raise_error(Minidusen::QuerySizeExceeded)
    end

    it 'raises when filtering' do
      expect { UserFilter.new.filter(User, 'a' * 129) }.to raise_error(Minidusen::QuerySizeExceeded)
    end

    it 'raises when filtering with an array' do
      expect { UserFilter.new.filter(User, ['a'] * 65) }.to raise_error(Minidusen::QuerySizeExceeded)
    end

  end

  describe 'with on_query_size_exceeded = :truncate' do

    around do |example|
      with_minidusen_settings(on_query_size_exceeded: :truncate) { example.run }
    end

    it 'cuts a longer query to the maximum size' do
      expect(token_values(Minidusen::Parser.parse('a ' * 63 + 'bcd efg'))).to eq(['a'] * 63 + ['bc'])
    end

    it 'parses a phrase that is cut off like any other query that does not follow the syntax' do
      query = Minidusen::Parser.parse('a' * 120 + ' "foo bar"')
      expect(token_values(query)).to eq(['a' * 120, '"foo', 'ba'])
    end

    it 'keeps the strings of an array that fit, cuts the first string that does not fit and drops the rest' do
      expect(token_values(Minidusen::Parser.parse(['a' * 100, 'b' * 50, 'c']))).to eq(['a' * 100, 'b' * 27])
      expect(token_values(Minidusen::Parser.parse(['a' * 127, 'b', 'c']))).to eq(['a' * 127])
      expect(token_values(Minidusen::Parser.parse(['a'] * 65))).to eq(['a'] * 64)
    end

    it 'filters with the truncated query' do
      match = User.create!(name: 'Abraham')
      # The cut drops "Isaac", which would match no record
      expect(UserFilter.new.filter(User, 'Abraham ' * 16 + 'Isaac').to_a).to eq([match])
    end

  end

  it 'raises an ArgumentError when on_query_size_exceeded is set to an unknown value' do
    expect { Minidusen.on_query_size_exceeded = 'truncate' }.to raise_error(ArgumentError, 'Minidusen.on_query_size_exceeded must be :error or :truncate, but is "truncate"')
    expect(Minidusen.on_query_size_exceeded).to eq(:truncate)
  end

  it 'ignores empty strings in an array, which would add conditions without counting towards the size' do
    expect(token_values(Minidusen::Parser.parse(['', 'a', "\0"] + [''] * 1000))).to eq(['a'])
    expect(UserFilter.new.filter(User, [''] * 1000).to_sql).not_to include('LIKE')
  end

  it 'allows queries of any size when max_query_size is nil' do
    with_minidusen_settings(max_query_size: nil) do
      expect(Minidusen::Parser.parse('a ' * 1000).size).to eq(1000)
    end
  end

end
