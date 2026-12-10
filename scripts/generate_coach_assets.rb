#!/usr/bin/env ruby
# frozen_string_literal: true

# Regenerates the question-bank Swift asset from docs/coach/question-bank.yaml.
# The app ships the 110 moves as an embedded JSON string so Core has no
# runtime dependency on bundle resources (the package is also compiled
# directly into the app target).
#
# Usage: ruby scripts/generate_coach_assets.rb

require 'yaml'
require 'json'
require 'fileutils'

ROOT = File.expand_path('..', __dir__)
SRC = File.join(ROOT, 'docs', 'coach', 'question-bank.yaml')
OUT = File.join(ROOT, 'Packages', 'ReadDeepCore', 'Sources', 'ReadDeepCore', 'Generated', 'CoachMoves.generated.swift')

bank = YAML.load_file(SRC)
entries = bank.fetch('entries')

# The question bank uses the short label "math"; the Swift contract uses
# GenreProfile.mathematics. Normalise here so the shipped asset and the
# filters in CoachMoveLibrary agree (SPEC §3.6).
GENRE_ALIASES = { 'math' => 'mathematics' }.freeze

moves = entries.map do |e|
  {
    'id' => e.fetch('id'),
    'genre' => GENRE_ALIASES.fetch(e['genre'], e['genre'] || 'any'),
    'subgenre' => e['subgenre'],
    'mode' => e['mode'],
    'stage' => e.fetch('stage'),
    'userState' => e['user_state'],
    'move' => e.fetch('move'),
    'examples' => e['examples'] || [],
    'whenNot' => e['when_not'] || [],
    'expectedSignal' => e['expected_signal']
  }
end

json = JSON.generate(moves)
raise 'unexpected raw-string delimiter in JSON' if json.include?('"""#')

swift = <<~SWIFT
  // GENERATED FILE — do not edit by hand.
  // Source: docs/coach/question-bank.yaml
  // Regenerate: ruby scripts/generate_coach_assets.rb
  import Foundation

  /// The 110 moves of coach-v1, embedded as JSON so ReadDeepCore works both as
  /// a SwiftPM module and as sources compiled into the app target.
  public enum CoachMoveAssets {
      public static let bankVersion = #{JSON.generate((bank['version'] || '0.1').to_s)}
      public static let count = #{moves.size}
      public static let json: String = #"""
  #{json}
  """#
  }
SWIFT

FileUtils.mkdir_p(File.dirname(OUT))
File.write(OUT, swift)
puts "wrote #{OUT} (#{moves.size} moves, #{json.bytesize} bytes)"
