#!/usr/bin/env perl
use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));

my $version = shift // die "Missing release version\n";
die "Invalid release version\n" unless $version =~ /\A\d+\.\d+\.\d+\z/;

# Only the introduction of the exact release is public. Subheadings start
# maintainer details. FHEM stops at blank lines and ignores lines starting with #.
my ($date, @notes);
my $active = 0;
while (<STDIN>) {
    if (/^##\s+\Q$version\E\s+—\s+(\d{4}-\d{2}-\d{2})\s*$/) {
        die "Duplicate changelog entry for $version\n" if defined $date;
        $date = $1;
        $active = 1;
        next;
    }
    $active = 0 if /^#{1,6}\s/;
    next unless $active;
    my $continuation = /^\s/;
    s/^\s+|\s+$//g;
    next unless length;
    if (s/^[-*]\s+//) {
        push @notes, $_;
    } elsif (@notes && $continuation) {
        $notes[-1] .= " $_";
    } else {
        die "Expected a changelog bullet for $version\n";
    }
}
die "Missing changelog notes for $version\n" unless @notes;
die "Use at most 23 changelog bullets for $version\n" if @notes > 23;
for (@notes) {
    s/\[([^\]]+)\]\([^)]+\)/$1/g;
    s/`([^`]+)`/$1/g;
    s/\*\*([^*]+)\*\*/$1/g;
}
print "PresenceSimulation v$version ($date)\n";
print "- $_\n" for @notes;
print "Details: https://github.com/Flachzange/FHEMPresenceSimulation/releases/tag/v$version\n";
