use Dwarf::Pragma;
use Test::More 0.88;
use FindBin qw($Bin);
use lib "$Bin/../../lib";

package T::Config::Base {
	use Dwarf::Pragma;
	use parent 'Dwarf::Config::Env';
	sub env_prefix { 'T_' }
}
package main;

BEGIN { binmode Test::More->builder->$_, ':utf8' for qw(output failure_output todo_output) }

package T::Config::Secrets {
	use Dwarf::Pragma;
	use parent -norequire, 'T::Config::Base';

	sub setup {
		my $self = shift;
		return (
			t_secret => {
				db    => { master => { password => $self->secret } },
				app   => { line => { id => 'public', secret => $self->secret } },
				list  => [ { token => $self->secret } ],
				named => $self->secret('T_EXPLICIT'),
			},
			plain => 'untouched',
		);
	}
}

package main;

my @names = qw/T_T_SECRET_APP_LINE_SECRET T_T_SECRET_DB_MASTER_PASSWORD T_T_SECRET_LIST_0_TOKEN T_EXPLICIT/;
sub reset_env { delete $ENV{$_} for @names }

subtest 'パスから ENV 名を組み、値を差し込む' => sub {
	reset_env;
	$ENV{$_} = "v:$_" for @names;
	my $config = T::Config::Secrets->new;
	is $config->get('t_secret')->{db}{master}{password}, 'v:T_T_SECRET_DB_MASTER_PASSWORD';
	is $config->get('t_secret')->{app}{line}{secret}, 'v:T_T_SECRET_APP_LINE_SECRET';
	is $config->get('t_secret')->{app}{line}{id}, 'public', 'マーカー以外は触らない';
	is $config->get('t_secret')->{list}[0]{token}, 'v:T_T_SECRET_LIST_0_TOKEN', '配列の中も辿る';
	is $config->get('t_secret')->{named}, 'v:T_EXPLICIT', '明示名はそのまま使う';
	is $config->get('plain'), 'untouched';
};

subtest '未設定の環境変数は undef になり、起動は止めない' => sub {
	reset_env;
	$ENV{T_T_SECRET_DB_MASTER_PASSWORD} = 'pw';
	my $config = eval { T::Config::Secrets->new };
	is $@, '';
	is $config->get('t_secret')->{db}{master}{password}, 'pw';
	is $config->get('t_secret')->{app}{line}{secret}, undef;
	is $config->get('t_secret')->{named}, undef;
};

subtest 'secret_entries は収集だけで、ENV を見ず、記述順に並ぶ' => sub {
	reset_env;
	my $entries = T::Config::Secrets->secret_entries;
	is_deeply [map { [$_->{path}, $_->{env}] } @$entries], [
		['t_secret/db/master/password', 'T_T_SECRET_DB_MASTER_PASSWORD'],
		['t_secret/app/line/secret',    'T_T_SECRET_APP_LINE_SECRET'],
		['t_secret/list/0/token',       'T_T_SECRET_LIST_0_TOKEN'],
		['t_secret/named',              'T_EXPLICIT'],
	], 'Config の記述順に並ぶ';
};

use App::Config::Base;

is(T::Config::Base->env_name_for('difference_api/secret'), 'T_DIFFERENCE_API_SECRET');
is(Dwarf::Config::Env->env_name_for('jwt/secret'), 'JWT_SECRET', 'Dwarf::Config::Env の既定は接頭辞なし');
is(T::Config::Base->env_prefix, 'T_', 'App 側で接頭辞を決める');
ok(App::Config::Base->isa('Dwarf::Config::Env'), 'App::Config::Base は Dwarf::Config::Env を継承する');

done_testing;
