# Changelog
All notable changes to this project will be documented in this file.

This project adheres to [Semantic Versioning](http://semver.org/spec/v2.0.0.html).


## Unreleased

### Breaking changes

-

### Compatible changes

-

## 1.1.1 2026-12-18

### Compatible changes

- Queries longer than `Minidusen.max_query_size` are now cut by default instead of raising `Minidusen::QuerySizeExceeded`. Most queries come from search fields, where searching with the first 128 characters is better than an error page. To raise an error, set `Minidusen.on_query_size_exceeded = :error`.

## 1.1.0 2026-12-04

### Breaking changes

- Queries longer than 128 characters now raise `Minidusen::QuerySizeExceeded`. A long query could keep the database busy for a long time. You can change the limit with `Minidusen.max_query_size`, or cut longer queries with `Minidusen.on_query_size_exceeded = :truncate`. The strings of an array query count together, as if separated by spaces. See the README.
- A minus only excludes a token at its start. `a:-foo` is now the field `a` with the value `-foo` (the minus was dropped), and `foo-x:1` is now a word (it was the excluded field `x`).
- Text in a phrase is no longer parsed as a field: `"foo x:1"` is now a phrase.
- Non-breaking spaces (U+00A0), ideographic spaces (U+3000) and other Unicode whitespace now separate tokens.
- Queries that don't follow the documented syntax (e.g. tokens not separated by whitespace, or unbalanced quotes) may be parsed differently. They never raise an error.

### Compatible changes

- Fix: Parsing a query now takes time linear in the query length. Long queries no longer take seconds to minutes to parse.
- Fix: Filtering a model class with a blank query now returns a scope instead of the class.
- Fix: Queries with null characters no longer raise an error on PostgreSQL. Null characters are removed before parsing. The strings of an array query are cleaned the same way, and lose invalid bytes like a query string.
- Fix: Queries given as an `ActiveSupport::SafeBuffer` are now parsed. Before, all their tokens had empty values.
- A `nil` query no longer raises `Minidusen::Parser::CannotParse`. Like a blank query, it filters nothing.
- README: Document the query syntax. Phrases are enclosed in double quotes, single quotes are ordinary characters.

## 1.0.1 2025-08-20

### Compatible changes

- Support filter aliases (#25). Thanks to @botandrose.

## 1.0.0 2025-07-31

### Breaking changes

- Add a `phrase` flag to tokens

## 0.11.2 2024-10-31

### Compatible changes

- Fix: Performance of queries using a negation ("-xxx") is improved by using an anti-join instead of a "NOT IN".

## 0.11.1 2024-08-22

### Compatible changes

- Fix: Use ActiveSupport.on_load for extending ActiveRecord

## 0.11.0 2024-03-18

### Breaking changes

- only parse strings with single colons as fields

## 0.10.1 2022-03-16

### Compatible changes

- Add Rails 7.0 and Ruby 3.0 to test matrix

## 0.10.0 2021-08-11

### Compatible changes

- Remove Rails 3.2 and Ruby < 2.5 from test matrix
- Add Rails 6.1 and Ruby 3.0 to test matrix

## 0.9.0 2019-06-12

### Compatible changes

- CHANGELOG to satisfy [Keep a Changelog](http://keepachangelog.com/en/1.0.0/) format.
- Use Rails 5.2 for tests instead of Rails 5.0
- Added Ruby 2.5.3 to test matrix
- Added support for Rails 6 RC1

## 0.8.0 2017-08-21

### Added
- Filters are now run in the context of the filter instance, not the filter class. This allows using private methods or instance variables.
