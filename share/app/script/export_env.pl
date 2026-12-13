#!/usr/bin/env perl
use strict;
use warnings;
use utf8;
use FindBin;
use lib "$FindBin::Bin/../lib";
use lib "$FindBin::Bin/../local/lib/perl5";
use Getopt::Long;
use Dwarf::Util qw/load_class/;
use App;
use App::Config::Base;
use Dwarf::Config::Export;

binmode STDOUT, ':utf8';
binmode STDERR, ':utf8';

GetOptions(
	'keys=s'   => \my $keys,
	'template' => \my $template,
) or die "usage: $0 [--keys ConfigName] [--template] [ValueConfigName]\n";
$keys //= 'Production';

my $c = App->new;
my $entries = Dwarf::Config::Export->entries("App::Config::$keys", $c);

if ($template) {
	print "# ENV 名は conf パスから生成 (", App::Config::Base->env_prefix, " + パスを大文字化)。キーの出どころ: App::Config::$keys\n";
	print "$_\n" for Dwarf::Config::Export->template_lines($entries);
	exit;
}

my $name = shift;
my $config;
if (defined $name) {
	my $class = "App::Config::$name";
	load_class($class);
	$config = $class->new(context => $c);
} else {
	$config = $c->config;
}

print "# generated from ", ref $config, " (keys: App::Config::$keys)\n";
print "$_\n" for Dwarf::Config::Export->lines($entries, $config);
