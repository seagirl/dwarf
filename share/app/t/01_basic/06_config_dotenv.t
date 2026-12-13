use Dwarf::Pragma;
use Test::More 0.88;
use Encode qw/decode_utf8/;
use File::Temp qw/tempfile/;
use FindBin qw($Bin);
use lib "$Bin/../../lib";
use Dwarf::Config::Dotenv;

BEGIN { binmode Test::More->builder->$_, ':utf8' for qw(output failure_output todo_output) }

sub write_env {
	my ($content) = @_;
	my ($fh, $path) = tempfile(UNLINK => 1);
	binmode $fh, ':utf8';
	print $fh $content;
	close $fh;
	return $path;
}

sub reset_env { delete $ENV{$_} for grep { /^T_DOTENV_/ } keys %ENV }

subtest '書式' => sub {
	reset_env;
	my $path = write_env(<<'ENV');
# コメント
T_DOTENV_PLAIN=plain

  T_DOTENV_SPACED  =  spaced value
T_DOTENV_DQ="double quoted # not comment"
T_DOTENV_SQ='single $quoted'
export T_DOTENV_EXPORT=exported
T_DOTENV_EMPTY=
T_DOTENV_EQ=a=b
ENV
	my $loaded = Dwarf::Config::Dotenv->load($path);
	is_deeply $loaded, [qw/T_DOTENV_PLAIN T_DOTENV_SPACED T_DOTENV_DQ T_DOTENV_SQ T_DOTENV_EXPORT T_DOTENV_EMPTY T_DOTENV_EQ/];
	is $ENV{T_DOTENV_PLAIN}, 'plain';
	is $ENV{T_DOTENV_SPACED}, 'spaced value';
	is $ENV{T_DOTENV_DQ}, 'double quoted # not comment';
	is $ENV{T_DOTENV_SQ}, 'single $quoted';
	is $ENV{T_DOTENV_EXPORT}, 'exported';
	is $ENV{T_DOTENV_EMPTY}, '';
	is $ENV{T_DOTENV_EQ}, 'a=b';
};

subtest '既存の環境変数は上書きしない' => sub {
	reset_env;
	local $ENV{T_DOTENV_KEEP} = 'original';
	my $path = write_env("T_DOTENV_KEEP=from_file\nT_DOTENV_NEW=new\n");
	my $loaded = Dwarf::Config::Dotenv->load($path);
	is_deeply $loaded, ['T_DOTENV_NEW'];
	is $ENV{T_DOTENV_KEEP}, 'original';
	is $ENV{T_DOTENV_NEW}, 'new';
};

subtest '不正な行は warn して無視' => sub {
	reset_env;
	my @warnings;
	local $SIG{__WARN__} = sub { push @warnings, decode_utf8($_[0]) };
	my $path = write_env("T_DOTENV_OK=ok\nthis is not valid\n1BAD=x\nT_DOTENV_OK2=ok2\n");
	my $loaded = Dwarf::Config::Dotenv->load($path);
	is_deeply $loaded, [qw/T_DOTENV_OK T_DOTENV_OK2/];
	is scalar @warnings, 2;
	like $warnings[0], qr/^\[dotenv\] \Q$path\E:2: 不正な行を無視しました$/;
	like $warnings[1], qr/^\[dotenv\] \Q$path\E:3: 不正な行を無視しました$/;
};

subtest 'ファイルが無ければ何もしない' => sub {
	is_deeply(Dwarf::Config::Dotenv->load('/nonexistent/.env'), []);
	is_deeply(Dwarf::Config::Dotenv->load(undef), []);
};

subtest 'Config::Base から読まれる' => sub {
	reset_env;
	my $path = write_env("T_DOTENV_BASE=from_dotenv\n");

	package T::Config::Dotenv {
		use Dwarf::Pragma;
		use parent 'App::Config::Base';
		our $env_file;
		sub env_file { $env_file }
		sub setup {
			my $self = shift;
			return (db => { password => $self->secret('T_DOTENV_BASE') });
		}
	}
	$T::Config::Dotenv::env_file = $path;

	my $config = T::Config::Dotenv->new;
	is $config->get('db')->{password}, 'from_dotenv';
};

done_testing;
