use Dwarf::Pragma;
use Test::More 0.88;
use FindBin qw($Bin);
use lib "$Bin/../../lib";
use Dwarf::Config::Migrate;

BEGIN { binmode Test::More->builder->$_, ':utf8' for qw(output failure_output todo_output) }

package App::Config::TMigrateKeys {
	use Dwarf::Pragma;
	use parent 'App::Config::Base';

	sub setup {
		my $self = shift;
		return (
			db   => { master => { password => $self->secret } },
			app  => {
				line    => { id => '', secret => $self->secret },
				twitter => { client_id => '', client_secret => $self->secret },
			},
			jwt  => { secret => $self->secret, expires => 1 },
			hash => { secret => $self->secret },
			difference_api => { secret => $self->secret },
			payment => {
				amazon => { enabled => 0, access_key_id => $self->secret },
			},
			sentry => { dsn => $self->secret },
			multi  => { lines => $self->secret },
		);
	}
}

package main;

my $source = <<'PM';
package App::Config::TMigrateTarget;
use Dwarf::Pragma;
use parent 'Dwarf::Config';

sub setup {
	my $self = shift;
	return (
		url => {
			base => 'http://example.com', # コメント { に惑わされない
		},
		db => {
			master => {
				dsn      => 'dbi:Pg:dbname=postgres; host=db',
				password => 'pw',
			},
		},
		app => {
			line => {
				id     => 'line-id',
				secret => 'it\'s secret',
			},
			twitter => {
				id     => 'tw-id',
				secret => 'tw-secret',
			},
		},
		jwt => {
			secret  => "a6f5",
			expires => 1,
		},
		payment => {
			amazon => { enabled => 0, access_key_id => 'AKIA' },
		},
		sentry => {
			dsn => undef,
		},
		multi => {
			lines => 'a' .
				'b',
		},
	);
}

1;
PM

eval $source; die $@ if $@;
my $config  = App::Config::TMigrateTarget->new;
my $entries = App::Config::TMigrateKeys->secret_entries;

my ($new, $report) = Dwarf::Config::Migrate->rewrite(source => $source, config => $config, entries => $entries, base_class => 'App::Config::Base');
my %action = map { $_->{path} => $_->{action} } @$report;

is $action{'db/master/password'}, 'replace';
like $new, qr/^\t\t\t\tpassword => \$self->secret,$/m, 'ネストした値を置換';
like $new, qr/dsn      => 'dbi:Pg:dbname=postgres; host=db',/, 'シークレットでない行は触らない';

is $action{'app/line/secret'}, 'replace';
like $new, qr/^\t\t\t\tsecret => \$self->secret,$/m, "エスケープ付き文字列も値一致で置換";
unlike $new, qr/it\\'s secret/, '元の値は残らない';

is $action{'app/twitter/client_secret'}, 'add', 'キーが無ければ親ブロックに追加';
like $new, qr/^\t\t\t\tsecret => 'tw-secret',\n\t\t\t\tclient_secret => \$self->secret,\n\t\t\t\},/m, '親ブロックの末尾に追加され、既存の secret 行は残る';

is $action{'jwt/secret'}, 'replace';
like $new, qr/^\t\t\tsecret  => \$self->secret,\n\t\t\texpires => 1,/m, 'ダブルクオートの値も置換、兄弟は維持';

is $action{'hash/secret'}, 'add';
like $new, qr/^\t\thash => \{\n\t\t\tsecret => \$self->secret,\n\t\t\},\n/m, 'トップレベルのブロックごと追加';
is $action{'difference_api/secret'}, 'add';

is $action{'payment/amazon/access_key_id'}, 'replace', '1 行ブロック内の値';
like $new, qr/amazon => \{ enabled => 0, access_key_id => \$self->secret \},/, '1 行ブロック内を置換';

is $action{'sentry/dsn'}, 'replace', 'undef も置換';
like $new, qr/^\t\t\tdsn => \$self->secret,$/m;

is $action{'multi/lines'}, 'not_found', '複数行の値は見つからずとして報告';
like $new, qr/lines => 'a' \.\n/, '複数行の値は触らない';

like $new, qr/^use parent 'App::Config::Base';$/m, '親クラスを差し替え';

subtest '書き換え後のコードが動き、secret_entries が期待どおり' => sub {
	(my $code = $new) =~ s/TMigrateTarget/TMigrateResult/;
	eval $code; is $@, '', 'コンパイルできる';
	my @paths = map { $_->{path} } @{ App::Config::TMigrateResult->secret_entries };
	is_deeply \@paths, [qw{db/master/password app/line/secret app/twitter/client_secret jwt/secret payment/amazon/access_key_id sentry/dsn hash/secret difference_api/secret}], '書き換え後のファイルの記述順';
};

subtest '値が一致しないときは触らない' => sub {
	(my $src = $source) =~ s/TMigrateTarget/TMigrateOther/;
	eval $src; die $@ if $@;
	my $other = App::Config::TMigrateOther->new;
	$other->{db}{master}{password} = 'different';
	my ($out, $rep) = Dwarf::Config::Migrate->rewrite(source => $src, config => $other, entries => $entries, base_class => 'App::Config::Base');
	my ($r) = grep { $_->{path} eq 'db/master/password' } @$rep;
	is $r->{action}, 'mismatch';
	like $out, qr/password => 'pw',/;
};

subtest '移行済みなら何もしない' => sub {
	my ($out, $rep) = Dwarf::Config::Migrate->rewrite(source => $new, config => $config, entries => $entries);
	is $out, $new;
	is $rep->[0]{action}, 'already';
};

done_testing;
