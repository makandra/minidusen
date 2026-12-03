describe Minidusen::Parser, 'performance' do

  around do |example|
    with_minidusen_settings(max_query_size: nil) { example.run }
  end

  def self.repeat(pattern)
    lambda { |bytes| (pattern * (bytes / pattern.bytesize + 1)).byteslice(0, bytes) }
  end

  query_builders = {
    'many short words' => repeat('foo '),
    'many fields' => repeat('field:value '),
    'words, phrases and fields' => repeat('foo a:b "x y" -c:"d e" '),
    'phrases that are not closed or not followed by whitespace' => repeat('"foo bar"x a:"b c"d "e '),
    'an unclosed quote followed by many words' => lambda { |bytes| '"' + repeat('foo ').call(bytes - 1) },
  }

  # Returns the fastest of a few runs to reduce noise
  def parse_time(query)
    GC.start
    Array.new(3) {
      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      Minidusen::Parser.parse(query)
      Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
    }.min
  end

  query_builders.each do |shape, build_query|
    describe "with #{shape}" do

      it 'parses a 64 KB query in well under a second' do
        expect(parse_time(build_query.call(64 * 1024))).to be < 1
      end

      it 'takes time linear in the query length' do
        small_time = parse_time(build_query.call(32 * 1024))
        large_time = parse_time(build_query.call(128 * 1024))
        # Allow for noise: 4 times the input may take up to 6 times as long, or up to 0.25 seconds
        expect(large_time).to be <= [6 * small_time, 0.25].max
      end

    end
  end

end
