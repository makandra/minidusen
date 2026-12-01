require 'strscan'

module Minidusen
  class Parser

    class CannotParse < StandardError; end

    TEXT_QUERY = /(?:(-)?"([^"]+)"|(-)?(\S+))/
    FIELD_QUERY = /(?:\s|^|(-))(\w+):(?!:)#{TEXT_QUERY}/

    # Continuations of a FIELD_QUERY match that began before the scan position (see PendingField)
    FIELD_NAME_QUERY = /(\w+):(?!:)#{TEXT_QUERY}/
    FIELD_NAME_REST_QUERY = /(\w*):(?!:)#{TEXT_QUERY}/
    FIELD_VALUE_QUERY = /(?!:)#{TEXT_QUERY}/

    # The bytes that \w and \s match. Both only match ASCII characters.
    WORD_BYTES = Array.new(256) { |byte| byte < 128 && byte.chr.match?(/\w/) }
    SPACE_BYTES = Array.new(256) { |byte| byte < 128 && byte.chr.match?(/\s/) }
    MINUS_BYTE = '-'.ord
    COLON_BYTE = ':'.ord

    # Describes the end of the text we kept between field tokens:
    # - size: Its length in bytes.
    # - word_start: Where its trailing run of \w characters begins (= size if it doesn't end with one).
    # - pending_field: The beginning of a field token at its end, or nil.
    Tail = Struct.new(:size, :word_start, :pending_field)

    # The beginning of a FIELD_QUERY match at the end of the kept text, which did not match
    # because of the text that followed it. Once that text is removed as part of another field
    # token, it may match together with the text that follows now.
    # - start: Where the match would begin in the kept text.
    # - exclude: Whether it begins with a minus sign.
    # - name_start, name_end: The part of the field name in the kept text (may be empty).
    # - colon: Whether the kept text ends with the colon after the name.
    PendingField = Struct.new(:start, :exclude, :name_start, :name_end, :colon)

    private_constant :FIELD_NAME_QUERY, :FIELD_NAME_REST_QUERY, :FIELD_VALUE_QUERY,
      :WORD_BYTES, :SPACE_BYTES, :MINUS_BYTE, :COLON_BYTE, :Tail, :PendingField

    class << self

      def parse(object)
        case object
        when Query
          object
        when String
          parse_string(object)
        when Array
          parse_array(object)
        else
          raise CannotParse, "Cannot parse #{object.inspect}"
        end
      end

      private

      def parse_string(string)
        string = string.encode('UTF-8', invalid: :replace, undef: :replace, replace: '')
        query = Query.new
        text = extract_field_query_tokens(string, query)
        extract_text_query_tokens(text, query)
        query
      end

      def parse_array(array)
        tokens = array.map { |string|
          string.is_a?(String) or raise CannotParse, "Cannot parse an array of #{string.class}"
          Token.new(:field => 'text', :value => string)
        }
        Query.new(tokens)
      end

      def extract_text_query_tokens(query_string, query)
        query_string.scan(TEXT_QUERY) do
          phrase = !$2.nil?
          value = "#{$2}#{$4}"
          exclude = "#{$1}#{$3}" == "-"
          options = { :field => 'text', :value => value, :exclude => exclude, :phrase => phrase }
          query << Token.new(options)
        end
      end

      # Adds the field tokens to the query and returns the remaining text.
      #
      # The result is the same as if we removed the leftmost FIELD_QUERY match from the string
      # until no match is left. Earlier versions did exactly that, which takes quadratic time.
      # Note that removing a match joins the text before and after it, which can form a new match:
      # "foo-x:\"1\":bar" becomes "foo:bar" after removing "-x:\"1\"".
      #
      # Instead we scan the string once and keep the text between matches. Only the end of the
      # kept text can begin such a new match (a PendingField), so we check it against the
      # following text after each match. Since completing a pending field removes it from the
      # kept text and can expose an earlier one, we keep a stack of Tails for the lengths the
      # kept text had.
      #
      # Positions are byte offsets, so the kept text is a binary String.
      def extract_field_query_tokens(query_string, query)
        scanner = StringScanner.new(query_string, fixed_anchor: true)
        kept = String.new(encoding: Encoding::BINARY)
        tails = [describe_tail(kept, nil)]

        loop do
          tail = tails.last
          pending = tail.pending_field

          if pending && scanner.scan(continuation_query(pending))
            group_offset = pending.colon ? 0 : 1
            field = kept.byteslice(pending.name_start, pending.name_end - pending.name_start)
            field.force_encoding(query_string.encoding)
            field << scanner[1] unless pending.colon
            query << field_token(field, pending.exclude, scanner[group_offset + 2], scanner[group_offset + 4])

            kept.slice!(pending.start..-1)
            tails.pop while tails.last.size > kept.bytesize
            tails << describe_tail(kept, tails.last) if tails.last.size < kept.bytesize
          else
            text_start = scanner.pos
            if scanner.scan_until(FIELD_QUERY)
              query << field_token(scanner[2], scanner[1] == '-', scanner[4], scanner[6])

              match_start = scanner.pos - scanner.matched_size
              if match_start > text_start
                kept << binary_slice(query_string, text_start, match_start)
                tails << describe_tail(kept, tail)
              end
            else
              kept << binary_slice(query_string, text_start, query_string.bytesize)
              break
            end
          end
        end

        kept.force_encoding(query_string.encoding)
      end

      def field_token(field, exclude, phrase_value, word_value)
        phrase = !phrase_value.nil?
        value = "#{phrase_value}#{word_value}"
        Token.new(:field => field, :value => value, :exclude => exclude, :phrase => phrase)
      end

      def continuation_query(pending)
        if pending.colon
          FIELD_VALUE_QUERY
        elsif pending.name_start == pending.name_end
          FIELD_NAME_QUERY
        else
          FIELD_NAME_REST_QUERY
        end
      end

      def binary_slice(string, from, to)
        string.byteslice(from, to - from).force_encoding(Encoding::BINARY)
      end

      # Describes the end of the kept text. base is the Tail of a prefix of it (or nil).
      def describe_tail(kept, base)
        size = kept.bytesize
        word_start = word_start(kept, size, base)

        if size > 0 && kept.getbyte(size - 1) == COLON_BYTE
          name_end = size - 1
          name_start = word_start(kept, name_end, base)
          colon = true
          # A colon without a name before it can't be part of a field token
          return Tail.new(size, word_start, nil) if name_start == name_end
        else
          name_end = size
          name_start = word_start
          colon = false
        end

        pending =
          if name_start == 0
            PendingField.new(0, false, name_start, name_end, colon) # the match would begin with ^
          elsif SPACE_BYTES[kept.getbyte(name_start - 1)]
            PendingField.new(name_start - 1, false, name_start, name_end, colon)
          elsif kept.getbyte(name_start - 1) == MINUS_BYTE
            PendingField.new(name_start - 1, true, name_start, name_end, colon)
          end

        Tail.new(size, word_start, pending)
      end

      # Returns where the run of \w characters ending at the given position begins.
      # We only look back to the end of base and use its result beyond that,
      # so we don't scan the same characters over and over.
      def word_start(kept, position, base)
        floor = base ? base.size : 0
        while position > floor && WORD_BYTES[kept.getbyte(position - 1)]
          position -= 1
        end
        if position == floor && base
          base.word_start
        else
          position
        end
      end

    end

  end
end
