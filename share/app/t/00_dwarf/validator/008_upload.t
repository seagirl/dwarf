use Dwarf::Pragma;
use Test::More;
use Dwarf::Validator;
use Dwarf::Validator::Upload;
use Dwarf::Request;
use Plack::Test;
use HTTP::Request::Common;

my $file = "t/00_dwarf/file/sample.jpg";

my @backends = qw( Server MockHTTP );
sub flip_backend { $Plack::Test::Impl = shift @backends }

local $ENV{PLACK_SERVER} = "HTTP::Server::PSGI";

my $app = sub {
	my $q = Dwarf::Request->new(shift);
	my $u = Dwarf::Validator::Upload->new($q, 'image');
	is($u->size, 3801);
	is($u->type, 'image/jpeg');
	return [200, ['Content-Type' => 'text/plain'], ['ok']];
};

test_psgi $app, sub {
	my $cb = shift;
	$cb->(POST "/", Content_Type => 'form-data', Content => [
		image => [ $file ],
	]);
} while flip_backend;

done_testing;