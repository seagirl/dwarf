use Dwarf::Pragma;
use Test::More 0.88;
use Plack::Request;
use Dwarf::Session::State::Bearer;

sub req {
	my %headers = @_;
	my $env = { REQUEST_METHOD => 'GET', PATH_INFO => '/', SERVER_NAME => 'localhost', SERVER_PORT => 80, 'psgi.url_scheme' => 'http' };
	$env->{HTTP_AUTHORIZATION}   = $headers{authorization}   if defined $headers{authorization};
	$env->{HTTP_X_AUTHORIZATION} = $headers{x_authorization} if defined $headers{x_authorization};
	return Plack::Request->new($env);
}

my $with_alt    = Dwarf::Session::State::Bearer->new(alt_header => 'X-Authorization');
my $without_alt = Dwarf::Session::State::Bearer->new;

subtest 'Authorization: Bearer is used as is' => sub {
	is $with_alt->authorization(req(authorization => 'Bearer a', x_authorization => 'Bearer b')), 'Bearer a';
	is $without_alt->authorization(req(authorization => 'Bearer a')), 'Bearer a';
};

subtest 'alt header is used when Authorization is not Bearer' => sub {
	is $with_alt->authorization(req(authorization => 'Basic xxx', x_authorization => 'Bearer b')), 'Bearer b';
	is $with_alt->authorization(req(x_authorization => 'Bearer b')), 'Bearer b';
};

subtest 'alt header is ignored when not configured' => sub {
	is $without_alt->authorization(req(authorization => 'Basic xxx', x_authorization => 'Bearer b')), 'Basic xxx';
	is $without_alt->authorization(req(x_authorization => 'Bearer b')), '';
};

subtest 'alt header is ignored unless it is Bearer' => sub {
	is $with_alt->authorization(req(authorization => 'Basic xxx', x_authorization => 'Basic yyy')), 'Basic xxx';
	is $with_alt->authorization(req(x_authorization => 'Token b')), '';
};

done_testing;
