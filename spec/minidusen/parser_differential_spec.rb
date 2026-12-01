describe Minidusen::Parser, 'compared to the reference implementation' do

  seed = 20261201
  random_query_count = 5000

  # Pieces for random queries. Quotes, minus signs, colons and whitespace are repeated
  # to make the interesting combinations more likely.
  random_query_pieces = [
    '"', '"', '"', '-', '-', '-', ':', ':', ':',
    'a', 'b', 'x', 'Z', '1', '9', '_', '.', '/', '@', "'",
    'foo', 'a:', 'x:', 'ab:', '-y:', 'a:"1"', '"x y"', '::',
    ' ', ' ', ' ', "\t", "\n", "\r\n",
    'ä', 'é', '日', '👍', " ", "　",
  ]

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

  it 'returns the same tokens for all characterization examples' do
    expect(differences(ParserSyntaxExamples.inputs)).to eq([])
  end

  it 'returns the same results for input that is not a String' do
    inputs = [nil, 1, :foo, [], ['a', 'b c', '-d'], ['a', 1], "a\xFFb".dup.force_encoding('UTF-8'), "a\xFFb".b, 'Ärger'.encode('ISO-8859-1')]
    expect(differences(inputs)).to eq([])
  end

  it "returns the same tokens for #{random_query_count} random queries (seed #{seed})" do
    random = Random.new(seed)
    inputs = Array.new(random_query_count) do
      Array.new(random.rand(0..30)) { random_query_pieces[random.rand(random_query_pieces.size)] }.join
    end
    expect(differences(inputs)).to eq([])
  end

end
