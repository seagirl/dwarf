#!/usr/bin/env perl
use strict;
use warnings;
use utf8;
use FindBin;
use lib "$FindBin::Bin/../lib";
use lib "$FindBin::Bin/../local/lib/perl5";
use Getopt::Long;
use File::Copy qw/copy/;
use File::Temp qw/tempfile/;
use Dwarf::Util qw/load_class/;
use App;
use Dwarf::Config::Export;
use Dwarf::Config::Migrate;

binmode STDOUT, ':utf8';
binmode STDERR, ':utf8';

GetOptions(
	'keys=s'    => \my $keys,
	'dry-run'   => \my $dry_run,
) or die "usage: $0 [--keys ConfigName] [--dry-run] <ConfigName>  (.env の内容を標準出力、報告と diff を標準エラーに出す)\n";
$keys //= 'Production';

my $name = shift or die "対象の Config 名を指定してください\n";

my $file = "$FindBin::Bin/../lib/App/Config/$name.pm";
die "$file が無い\n" unless -f $file;
open my $fh, '<:encoding(UTF-8)', $file or die $!;
my $source = do { local $/; <$fh> };
close $fh;

if ($source =~ /\$self->secret\b/) {
	print STDERR "$name はすでに secret() を使っています。何もしません\n";
	exit;
}

my $c = App->new;
my $entries = Dwarf::Config::Export->entries("App::Config::$keys", $c);
my $class = "App::Config::$name";
load_class($class);
my $config = $class->new(context => $c);

print "# generated from $class\n";
print "$_\n" for Dwarf::Config::Export->lines($entries, $config);

my ($new_source, $report) = Dwarf::Config::Migrate->rewrite(
	source   => $source,
	config   => $config,
	entries  => $entries,
	base_class => 'App::Config::Base',
);

print STDERR "== 書き換えの報告\n";
for my $r (@$report) {
	printf STDERR "%-10s %-45s %s%s\n", $r->{action}, $r->{path}, $r->{detail} // '', (defined $r->{line} ? " (line $r->{line})" : '');
}

if ($dry_run) {
	print STDERR "== diff (dry-run、書き込みなし)\n";
	my ($tmp, $tmp_path) = tempfile(UNLINK => 1);
	binmode $tmp, ':encoding(UTF-8)';
	print $tmp $new_source;
	close $tmp;
	open my $diff, '-|', 'diff', '-u', $file, $tmp_path or die $!;
	print STDERR $_ while <$diff>;
	close $diff;
	exit;
}

copy $file, "$file.bak" or die "バックアップに失敗: $!";
open my $w, '>:encoding(UTF-8)', $file or die $!;
print $w $new_source;
close $w;
print STDERR "$file を書き換えました (バックアップ: $file.bak)\n";
