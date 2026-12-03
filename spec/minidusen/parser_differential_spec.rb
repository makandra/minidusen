describe Minidusen::Parser, 'compared to the reference implementation' do

  # The reference implementation has no size limit
  around do |example|
    with_minidusen_settings(max_query_size: nil) { example.run }
  end

  seed = 20261201
  query_count = 5000

  word_characters = [*'a'..'z', *'A'..'Z', *'0'..'9', '_', '.', '/', '@', '%', "'", 'ä', 'é', '日', '👍']
  phrase_characters = word_characters + [' ', ' ', '-', "\t", "\u00A0"]
  separators = [' ', '  ', "\t", "\n", "\r\n", "\f", "\v"]
  field_names = ['a', 'city', 'file_type', 'Field2', '_', '9', 'a_very_long_field_name']

  def tokens(parser, input)
    parser.parse(input).map do |token|
      [token.field, token.value, token.exclude?, token.phrase?, token.field.encoding.to_s, token.value.encoding.to_s]
    end
  rescue Minidusen::Parser::CannotParse => e
    e.message
  end

  def differences(inputs)
    inputs.each_with_object([]) do |input, differences|
      expected = tokens(ReferenceParser, input)
      actual = tokens(Minidusen::Parser, input)
      if actual != expected
        differences << { input: input, expected: expected, actual: actual }
      end
    end
  end

  it 'returns the same results for input that is not a String' do
    inputs = [nil, 1, :foo, [], ['a', 'b c', '-d'], ['a', 1], "a\xFFb".dup.force_encoding('UTF-8'), "a\xFFb".b, 'Ärger'.encode('ISO-8859-1')]
    expect(differences(inputs)).to eq([])
  end

  it "returns the same tokens for #{query_count} random well-formed queries (seed #{seed})" do
    random = Random.new(seed)
    pick = lambda { |choices| choices[random.rand(choices.size)] }
    # A word may contain a minus, a colon or a quote, but must not begin with one.
    # A word with a colon may be a field. We leave out a minus there, because the old parser read it as the
    # start of an excluded field (foo-x:1) or dropped it from a field value (a:-foo), which we changed on purpose.
    # We also leave out a quote, which would begin an unclosed phrase as a field value (a:"foo).
    word = lambda {
      characters = pick.call(word_characters) + Array.new(random.rand(0..6)) { pick.call(word_characters + ['-', ':', '"']) }.join
      characters.include?(':') ? characters.delete('-"') : characters
    }
    phrase = lambda { '"' + Array.new(random.rand(1..8)) { pick.call(phrase_characters) }.join + '"' }
    text = lambda { random.rand < 0.7 ? word.call : phrase.call }
    field = lambda { pick.call(field_names) + ':' + text.call }
    token = lambda { (random.rand < 0.3 ? '-' : '') + (random.rand < 0.3 ? field.call : text.call) }
    separator = lambda { pick.call(separators) }

    inputs = Array.new(query_count) do
      query = Array.new(random.rand(0..10)) { token.call }.join(separator.call)
      query = separator.call + query if random.rand < 0.2
      query += separator.call if random.rand < 0.2
      query
    end

    expect(differences(inputs)).to eq([])
  end

end

describe Minidusen::Parser, 'with arbitrary input' do

  # Search long queries in full
  around do |example|
    with_minidusen_settings(max_query_size: nil) { example.run }
  end

  seed = 20261201
  query_count = 5000

  pieces = [
    '"', '"', '"', '-', '-', '-', ':', ':', ':',
    'a', 'b', 'x', 'Z', '1', '9', '_', '.', '/', '@', "'",
    'foo', 'a:', 'x:', 'ab:', '-y:', 'a:"1"', '"x y"', '::',
    ' ', ' ', ' ', "\t", "\n", "\r\n",
    'ä', 'é', '日', '👍', "\u00A0", "\u3000", "\u200B",
    'city:', 'email:', '-city:', '%', '\\', "\0",
  ]
  search_every = 20

  def well_formed?(query)
    query.is_a?(Minidusen::Query) && query.all? do |token|
      (token.field == 'text' || token.field.match?(/\A\w+\z/)) &&
        token.value.is_a?(String) && !token.value.empty? &&
        [true, false].include?(token.exclude?) && [true, false].include?(token.phrase?)
    end
  end

  it "never raises and returns well-formed tokens for #{query_count} random queries, searching with every #{search_every}th (seed #{seed})" do
    User.create!(name: 'Foo Bar', city: 'Foohausen', email: 'foo@bar.com')
    Recipe.create!(name: 'Foo Bar', category: Recipe::Category.create!(name: 'Foo'))
    random = Random.new(seed)
    problems = []

    query_count.times do |index|
      input = Array.new(random.rand(0..30)) { pieces[random.rand(pieces.size)] }.join
      begin
        query = Minidusen::Parser.parse(input)
        unless well_formed?(query)
          problems << { input: input, tokens: query.map { |token| [token.field, token.value, token.exclude?, token.phrase?] } }
        end
        # We don't search for characters outside the Basic Multilingual Plane (like emoji). Our MySQL test
        # connection uses MySQL's 3-byte utf8 charset (Gemika's default), which can't compare them.
        if index % search_every == 0 && !input.match?(/[\u{10000}-\u{10FFFF}]/)
          search_all_models(input)
        end
      rescue StandardError => e
        problems << { input: input, error: e }
      end
    end

    expect(problems).to eq([])
  end

  it "never raises and returns well-formed tokens for #{query_count} random queries cut at a random size (seed #{seed})" do
    random = Random.new(seed)
    problems = []

    query_count.times do
      input = Array.new(random.rand(0..30)) { pieces[random.rand(pieces.size)] }.join
      max_query_size = random.rand(0..input.size)
      begin
        with_minidusen_settings(max_query_size: max_query_size, on_query_size_exceeded: :truncate) do
          query = Minidusen::Parser.parse(input)
          unless well_formed?(query) && query.sum { |token| token.value.size } <= max_query_size
            problems << { input: input, max_query_size: max_query_size, tokens: query.map { |token| [token.field, token.value, token.exclude?, token.phrase?] } }
          end
        end
      rescue StandardError => e
        problems << { input: input, max_query_size: max_query_size, error: e }
      end
    end

    expect(problems).to eq([])
  end

end
