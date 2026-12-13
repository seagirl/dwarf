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

	subtest 'FILE_MIME' => sub {
		my $v = Dwarf::Validator->new($q);
		$v->check(
			'image' => [qw/FILE_NOT_NULL/, [FILE_MIME => 'image/(gif|jpeg|png)']],
		);
		_dump_error($v);
		ok !$v->has_error;
	};

	subtest 'FILE_MIME fail' => sub {
		my $v = Dwarf::Validator->new($q);
		$v->check(
			'image' => [qw/FILE_NOT_NULL/, [FILE_MIME => 'image/png']],
		);
		_dump_error($v);
		ok $v->has_error;
	};

	subtest 'FILE_EXT' => sub {
		my $v = Dwarf::Validator->new($q);
		$v->check(
			'image' => [qw/FILE_NOT_NULL/, [FILE_EXT => 'jpg']],
		);
		_dump_error($v);
		ok !$v->has_error;
	};

	subtest 'FILE_EXT fail' => sub {
		my $v = Dwarf::Validator->new($q);
		$v->check(
			'image' => [qw/FILE_NOT_NULL/, [FILE_EXT => 'jpeg']],
		);
		_dump_error($v);
		ok $v->has_error;
	};

	return [200, ['Content-Type' => 'text/plain'], ['ok']];
};

test_psgi $app, sub {
	my $cb = shift;
	$cb->(POST "/", Content_Type => 'form-data', Content => [
		image => [ $file ],
	]);
} while flip_backend;

sub _dump_error {
	my ($v) = @_;
	if ($v->has_error) {
		while (my ($param, $detail) = each %{ $v->errors }) {
			#warn $param;
			#warn Dumper $detail;
		}
	}
}

done_testing;
