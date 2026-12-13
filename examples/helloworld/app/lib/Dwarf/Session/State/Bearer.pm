package Dwarf::Session::State::Bearer;
use Dwarf::Pragma;
use Digest::SHA qw/hmac_sha256/;
use JSON qw/decode_json/;
use MIME::Base64 qw/decode_base64url/;

sub new {
	my $class = shift;
	bless { @_ }, $class;
}

sub authorization {
	my ($self, $req) = @_;
	my $auth = $req->header('Authorization') // '';
	return $auth if $auth =~ /^Bearer\s+/i;

	my $alt_header = $self->{alt_header};
	return $auth unless defined $alt_header && length $alt_header;

	my $alt = $req->header($alt_header) // '';
	return $alt if $alt =~ /^Bearer\s+/i;
	return $auth;
}

sub get_session_id {
	my ($self, $req) = @_;
	my $auth = $self->authorization($req);
	return unless $auth =~ /^Bearer\s+(.+)$/i;

	my $payload = $self->_verify($1);
	return unless $payload;
	return $payload->{sid};
}

sub permissive { 0 }

# Bearer Token にはレスポンスフィルタ不要 (Set-Cookie を送らない)
sub response_filter {}
sub header_filter {}
sub html_filter {}
sub redirect_filter {}

sub _verify {
	my ($self, $token) = @_;

	my @parts = split /\./, $token;
	return unless @parts == 3;

	my $secret = $self->{secret} // '';
	return unless length $secret;

	my ($header_b64, $payload_b64, $sig_b64) = @parts;

	my $header = eval { decode_json(decode_base64url($header_b64)) };
	return if $@ || ref $header ne 'HASH';
	return unless ($header->{alg} // '') eq 'HS256';

	my $expected_sig = _base64url_encode(hmac_sha256("$header_b64.$payload_b64", $secret));
	return unless _secure_compare($sig_b64, $expected_sig);

	my $payload = eval { decode_json(decode_base64url($payload_b64)) };
	return if $@;

	return if $payload->{exp} && $payload->{exp} < time;

	return $payload;
}

sub _secure_compare {
	my ($a, $b) = @_;
	return 0 unless defined $a && defined $b && length($a) == length($b);
	my $diff = 0;
	$diff |= ord(substr($a, $_, 1)) ^ ord(substr($b, $_, 1)) for 0 .. length($a) - 1;
	return $diff == 0;
}

sub _base64url_encode {
	my ($data) = @_;
	require MIME::Base64;
	my $b64 = MIME::Base64::encode_base64($data, '');
	$b64 =~ tr{+/}{-_};
	$b64 =~ s/=+$//;
	return $b64;
}

1;
