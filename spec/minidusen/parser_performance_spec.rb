describe Minidusen::Parser, 'performance' do

  def self.repeat(pattern)
    lambda { |bytes| (pattern * (bytes / pattern.bytesize + 1)).byteslice(0, bytes) }
  end

  query_builders = {
    'many short words' => repeat('foo '),
    'many fields' => repeat('field:value '),
    'words, phrases and fields' => repeat('foo a:b "x y" -c:"d e" '),
    'a long word followed by fields that join with it' => lambda { |bytes|
      ('a' * (bytes / 2)) + repeat('-b-x:"1":"2"').call(bytes - bytes / 2)
    },
    'a word that grows with every removed field' => repeat('-x:"1"b'),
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
