use Dwarf::Pragma;
use Dwarf;
use Dwarf::Util qw/add_method/;
use Test::More 0.88;

package Mock::Sth { sub execute { 1 } sub fetchrow_array { () } }
package Mock::Dbh { sub prepare { bless {}, 'Mock::Sth' } sub do { 1 } }
package main;

sub c {
	my %additional_env = @_;

	my $env = {
		'REQUEST_METHOD'  => 'GET',
		'PATH_INFO'       => '/api/ping.json',
		'SERVER_NAME'     => 'localhost',
		'SERVER_PORT'     => '80',
		'psgi.url_scheme' => 'http',
		%additional_env,
	};

	my $c = Dwarf->new(env => $env);
	add_method($c, dbh => sub { bless {}, 'Mock::Dbh' });
	$c->load_plugins('HTTP::Session' => {});
	return $c;
}

subtest 'without jwt config: cookie session' => sub {
	my $c = c(HTTP_AUTHORIZATION => 'Bearer a.b.c');
	isa_ok $c->session->state, 'Dwarf::Session::State::Cookie';
	is $c->authorization, 'Bearer a.b.c';
};

subtest 'with jwt config: bearer session' => sub {
	my $c = c(HTTP_AUTHORIZATION => 'Bearer a.b.c');
	$c->conf(jwt => { secret => 'secret' });
	isa_ok $c->session->state, 'Dwarf::Session::State::Bearer';
	ok $c->session->is_fresh, 'invalid token makes fresh session';
};

subtest 'with jwt config but empty secret: cookie session' => sub {
	my $c = c(HTTP_AUTHORIZATION => 'Bearer a.b.c');
	$c->conf(jwt => { secret => '' });
	isa_ok $c->session->state, 'Dwarf::Session::State::Cookie';
};

subtest 'with jwt config and no bearer header: cookie session' => sub {
	my $c = c();
	$c->conf(jwt => { secret => 'secret' });
	isa_ok $c->session->state, 'Dwarf::Session::State::Cookie';
};

subtest 'alt authorization header' => sub {
	my $c = c(HTTP_X_AUTHORIZATION => 'Bearer a.b.c');
	$c->conf(jwt => { secret => 'secret', alt_authorization_header => 'X-Authorization' });
	is $c->authorization, 'Bearer a.b.c';
	isa_ok $c->session->state, 'Dwarf::Session::State::Bearer';
};

subtest 'alt authorization header is not configured' => sub {
	my $c = c(HTTP_X_AUTHORIZATION => 'Bearer a.b.c');
	$c->conf(jwt => { secret => 'secret' });
	is $c->authorization, '';
	isa_ok $c->session->state, 'Dwarf::Session::State::Cookie';
};

done_testing;
