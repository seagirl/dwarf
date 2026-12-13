package Dwarf::Module::SocialMedia::Apple;
use Dwarf::Pragma;
use parent 'Dwarf::Module';
use Dwarf::Util qw/encode_utf8/;
use Crypt::PK::ECC;
use Crypt::PK::RSA;
use Digest::SHA qw/sha256/;
use HTTP::Request::Common ();
use JSON;
use LWP::UserAgent;
use MIME::Base64 qw/encode_base64url decode_base64url decode_base64/;

use Dwarf::Accessor qw/
	ua urls
	key secret secret_path
	key_id team_id
	access_token id_token
	user_id name email
	on_error
/;

sub init {
	my $self = shift;

	$self->{ua}       ||= LWP::UserAgent->new;

	$self->{urls} ||= {
		api           => '',
		authorization => 'https://appleid.apple.com/auth/authorize',
		access_token  => 'https://appleid.apple.com/auth/token',
		keys          => 'https://appleid.apple.com/auth/keys',
	};

	$self->{on_error} ||= sub { die @_ };
}

sub authorized {
	my ($self, $will_die) = @_;
	$will_die ||= 1;
	my $authorized = defined $self->access_token;
	if ($will_die && !$authorized) {
		$self->on_error("Unauthorized");
	}
	return $authorized;
}

sub get_authorization_url {
	my ($self, %params) = @_;

	die 'key must be specified.' unless defined $self->key;
	die "redirect_uri must be specified." unless defined $params{redirect_uri};
	die "state must be specified." unless defined $params{state};
	die "nonce must be specified." unless defined $params{nonce};

	$params{client_id}     ||= $self->key;
	$params{response_type} ||= "code id_token";
	$params{response_mode} ||= "form_post";
	$params{scope}         ||= "name email";

	my $uri = URI->new($self->urls->{authorization});
	$uri->query_form(%params);
	return $uri;
}

sub request_access_token {
	my ($self, %params) = @_;

	die 'key must be specified.' unless defined $self->key;
	die 'secret must be specified.' unless defined $self->secret_path;
	die "redirect_uri must be specified." unless defined $params{redirect_uri};
	die "code must be specified." unless defined $params{code};

	$self->{secret} = $self->create_secret;

	$params{grant_type}      = "authorization_code";
	$params{client_id}     ||= $self->key;
	$params{client_secret} ||= $self->secret;

	my $res = $self->ua->post($self->urls->{access_token}, \%params);

	if ($res->code !~ /^2/) {
		$self->on_error->('Apple OAuth Error: Could not get access token: ' . $res->content);
		return;
	}

	my $decoded = decode_json $res->{_content};

	$self->access_token($decoded->{access_token});
	$self->id_token($decoded->{id_token});
}

sub show_user {
	my ($self, $nonce, $code) = @_;

	my $keys = $self->get_keys;

	my @parts = split(/\./, $self->id_token);
	my $header_decoded = decode_json(decode_base64($parts[0]));

	for my $key (@$keys) {
		next if $key->{kid} ne $header_decoded->{kid};

		my $rsa = Crypt::PK::RSA->new($key);
		my $payload = eval { $self->_decode_jwt($self->id_token, $rsa, $header_decoded->{alg}) };
		$self->on_error->('Apple OAuth Error: Could not decode id token: ' . $@) if $@;
		$self->on_error->('Apple OAuth Error: id token was expired') if $payload->{exp} < time;
		$self->on_error->('Apple OAuth Error: invalid iss') if $payload->{iss} ne 'https://appleid.apple.com';
		$self->on_error->('Apple OAuth Error: invalid aud') if ($payload->{aud} // '') ne $self->key;
		$self->on_error->('Apple OAuth Error: invalid nonce') if $payload->{nonce} ne $nonce;

		return $payload;
	}
}

sub create_secret {
	my ($self) = @_;

	my $now = $self->c->now->clone;

	my $header = encode_json({
		alg => 'ES256',
		kid => $self->key_id,
	});

	my $payload = encode_json({
		iss => $self->team_id,
		iat => $now->epoch,
		exp => $now->epoch + 60 * 60 * 24 * 150,
		aud => 'https://appleid.apple.com',
		sub => $self->key,
	});

	my $signing_input = encode_base64url($header) . '.' . encode_base64url($payload);

	my $pk = Crypt::PK::ECC->new($self->secret_path);
	my $sig = $pk->sign_message_rfc7518($signing_input, 'SHA256');

	return $signing_input . '.' . encode_base64url($sig);
}

sub get_keys {
	my ($self) = @_;

	my $res = $self->{ua}->get($self->urls->{keys});

	if ($res->code !~ /^2/) {
		$self->on_error->('Apple OAuth Error: Could not get keys: ' . $res->content);
		return;
	}

	my $decoded = eval { decode_json(encode_utf8 $res->content) };
	$self->on_error->('Apple OAuth Error: Could not decode keys: ' . $@) if $@;
	return $decoded->{keys};
}

# JWT decode + verify (RS256 only)
sub _decode_jwt {
	my ($self, $token, $rsa_key, $alg) = @_;

	my @parts = split(/\./, $token);
	die "Invalid JWT" unless @parts == 3;

	my $signing_input = $parts[0] . '.' . $parts[1];
	my $signature = decode_base64url($parts[2]);

	my $hash = $alg eq 'RS256' ? 'SHA256' : 'SHA256';
	my $valid = $rsa_key->verify_message($signature, $signing_input, $hash, 'v1.5');
	die "Invalid JWT signature" unless $valid;

	return decode_json(decode_base64url($parts[1]));
}

1;
