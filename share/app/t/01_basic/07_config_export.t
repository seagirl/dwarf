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
use Dwarf::Config::Export;

BEGIN { binmode Test::More->builder->$_, ':utf8' for qw(output failure_output todo_output) }

package App::Config::TExportKeys {
	use Dwarf::Pragma;
	use parent -norequire, 'T::Config::Base';

	sub setup {
		my $self = shift;
		return (
			t_export => {
				db   => { master => { password => $self->secret } },
				jwt  => { secret => $self->secret },
				hash => { secret => $self->secret },
				mfa  => { cipher_key => $self->secret },
				sso  => { nonce_suffix => $self->secret },
				app  => { line => { id => 'public', secret => $self->secret } },
				only_in_keys => $self->secret,
			},
		);
	}
}

package T::Config::Values {
	use Dwarf::Pragma;
	use parent 'Dwarf::Config';

	sub setup {
		return (
			t_export => {
				db   => { master => { password => 'pw' } },
				jwt  => { secret => 'jwt secret with spaces' },
				hash => { secret => q{it's quoted} },
				mfa  => { cipher_key => 'has#hash' },
				sso  => { nonce_suffix => q{say "hi"} },
				app  => { line => { id => 'public', secret => '' } },
			},
		);
	}
}

package main;

my $entries = Dwarf::Config::Export->entries('App::Config::TExportKeys', undef);
is scalar @$entries, 7, 'キー Config のマーカーを拾う';

my %line = map { split /=/, $_, 2 } Dwarf::Config::Export->lines($entries, T::Config::Values->new);
is scalar(keys %line), 7;
is $line{T_T_EXPORT_DB_MASTER_PASSWORD}, 'pw';
is $line{T_T_EXPORT_JWT_SECRET}, '"jwt secret with spaces"', '空白はダブルクオート';
is $line{T_T_EXPORT_HASH_SECRET}, q{"it's quoted"}, "' はダブルクオート";
is $line{T_T_EXPORT_MFA_CIPHER_KEY}, '"has#hash"', '# はダブルクオート';
is $line{T_T_EXPORT_SSO_NONCE_SUFFIX}, q{'say "hi"'}, '" はシングルクオート';
is $line{T_T_EXPORT_APP_LINE_SECRET}, '', '空文字は空';
is $line{T_T_EXPORT_ONLY_IN_KEYS}, '', '値 Config に無いパスは空';

my @template = Dwarf::Config::Export->template_lines($entries);
is scalar @template, 14, 'テンプレートはパスのコメント + 空行の組';
is $template[0], '# t_export/db/master/password', '記述順に並ぶ';
is $template[1], 'T_T_EXPORT_DB_MASTER_PASSWORD=';

eval { Dwarf::Config::Export->entries('T::Config::Values', undef) };
like $@, qr/Dwarf::Config::Env を継承していません/, 'Env を継承しないクラスは拒否';

done_testing;
