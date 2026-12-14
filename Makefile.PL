#!/usr/bin/perl

use 5.008001;
use strict;
use warnings;

use ExtUtils::MakeMaker 6.64;

my $version = MM->parse_version('grepmail');

WriteMakefile(
  NAME             => 'grepmail',
  DISTNAME         => 'grepmail',
  AUTHOR           => 'David Coppit <david@coppit.org>',
  VERSION_FROM     => 'grepmail',
  ABSTRACT_FROM    => 'grepmail',
  LICENSE          => 'gpl_2',
  MIN_PERL_VERSION => '5.008001',
  EXE_FILES        => ['grepmail'],

  CONFIGURE_REQUIRES => {
    'ExtUtils::MakeMaker' => '6.64',
  },

  PREREQ_PM => {
    'Date::Parse'               => 0,
    # 3.84 fixes a use-after-free when decoding entities (CVE-2026-8829)
    'HTML::Parser'              => '3.84',
    'Mail::Mbox::MessageParser' => '1.5300',
    # I don't really require such a new version, but some old OSes have a
    # version 1.11 that doesn't work right. Updating to the "real" 1.11 does
    # work right. Repro'd on a RHEL 5 Update 11 VM in AWS, running perl 5.8.8.
    'Time::Local'               => '1.2300',
  },

  TEST_REQUIRES => {
    'Test::More' => 0,
  },

  META_MERGE => {
    'meta-spec' => { version => 2 },
    provides => {
      grepmail => { file => 'grepmail', version => $version },
      'Grepmail::MIME' => { file => 'lib/Grepmail/MIME.pm',
        version => MM->parse_version('lib/Grepmail/MIME.pm') },
      'Grepmail::MaildirReader' => { file => 'lib/Grepmail/MaildirReader.pm',
        version => MM->parse_version('lib/Grepmail/MaildirReader.pm') },
      'Grepmail::TarArchive' => { file => 'lib/Grepmail/TarArchive.pm',
        version => MM->parse_version('lib/Grepmail/TarArchive.pm') },
      'Grepmail::DateSpec' => { file => 'lib/Grepmail/DateSpec.pm',
        version => MM->parse_version('lib/Grepmail/DateSpec.pm') },
    },
    prereqs => {
      runtime => {
        recommends => {
          # Allows complex date patterns for the -d option
          # 6.97 fixed warnings on perl 5.41.4 and later
          'Date::Manip' => '6.97',
          # Reduces memory consumption for the -u (unique) option
          'Digest::MD5' => 0,
        },
      },
      develop => {
        requires => {
          # For "make testspeed", which needs Benchmark::Timer::Compare from 0.7400. Raise this once 0.7400 is on CPAN;
          # until then CI can't install it.
          'Benchmark::Timer'    => '0.7300',
          'Statistics::Distributions' => 0,
          'Test::CPAN::Changes' => '0.4',
          'Test::Perl::Critic'  => 0,
          'Test::Pod'           => '1.41',
          'Test::Pod::Coverage' => '1.08',
        },
      },
    },
    resources => {
      repository => {
        type => 'git',
        url  => 'https://github.com/coppit/grepmail.git',
        web  => 'https://github.com/coppit/grepmail',
      },
      bugtracker => {
        web => 'https://github.com/coppit/grepmail/issues',
      },
    },
  },

  # Don't process the old directory
  NORECURS => 1,

  dist  => { COMPRESS => 'gzip -9f', SUFFIX => 'gz' },
  clean => { FILES => 'grepmail-*' },
);

package MY;

# Make CPAN Testers reports show every test's output, so that failures can be
# diagnosed from the report alone.
sub test_via_harness {
  my ($self, $perl, $tests) = @_;

  my $command = $self->SUPER::test_via_harness($perl, $tests);
  $command =~ s/\$\(TEST_VERBOSE\)/1/ if $ENV{AUTOMATED_TESTING};

  return $command;
}

# "make testspeed" compares the speed of this grepmail with grepmail.old.
# "make testspeed MMMP_OLD=<lib dir> MMMP_NEW=<lib dir>" instead compares this
# grepmail using two versions of Mail::Mbox::MessageParser.
sub postamble {
  return <<'EOF';
testspeed :: pure_all
	PERL_DL_NONLAZY=1 $(FULLPERLRUN) "-I$(INST_LIB)" "-I$(INST_ARCHLIB)" t/speed.pl $(MMMP_OLD) $(MMMP_NEW)
EOF
}
