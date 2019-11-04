package Dwarf::Module::SocialMedia::Rakuten;
use Dwarf::Pragma;
use parent 'Dwarf::Module';
use Dwarf::HTTP::Async;
use HTTP::Request::Common;
use JSON;
use LWP::UserAgent;
use MIME::Base64 qw/decode_base64 encode_base64url/;
use Dwarf::Util qw/safe_decode_json encode_utf8/;
use Digest::SHA qw/hmac_sha256_base64/;
use URI::Escape;

use Dwarf::Accessor qw/
	ua urls
	key secret
	access_token
	jwks
	user_id name profile_image sub
	on_error
/;

sub init {
	my $self = shift;

	$self->{ua}       ||= LWP::UserAgent->new;

	$self->{urls} ||= {
		api           => 'https://api.accounts.id.rakuten.co.jp/v1/openid/userinfo',
		access_token  => 'https://api.accounts.id.rakuten.co.jp/v1/oAuth/tokens',
		jwks          => 'https://api.accounts.id.rakuten.co.jp/v1/discovery/keys',
	};

	$self->{on_error} ||= sub { die @_ };
}

sub show_user {
	my $self = shift;

	die 'access token must be specified.' unless defined $self->access_token;

	my $req = POST($self->urls->{api});
	$req->header("Authorization" => "Bearer " . $self->access_token);
	
	my $res = $self->ua->request($req);

	my $content = eval { safe_decode_json(encode_utf8 $res->decoded_content) };
	if ($@) {
		warn "Couldn't decode JSON: $@";
		$content = $res->decoded_content;
	}

	return $content;
}

sub request_access_token {
	my ($self, %params) = @_;

	die 'key must be specified.' unless defined $self->key;
	die 'secret must be specified.' unless defined $self->secret;
	die "redirect_uri must be specified." unless defined $params{redirect_uri};
	die "code must be specified." unless defined $params{code};

	$params{grant_type}    ||= "authorization_code";
	$params{client_id}     ||= $self->key;
	$params{client_secret} ||= $self->secret;

	my $req = POST($self->urls->{access_token}, \%params);
	$req->authorization_basic($self->key, $self->secret);
	
	my $res = $self->ua->request($req);

	if ($res->code !~ /^2/) {
		$self->on_error->('Rakuten OAuth Error: Could not get access token.');
		return;
	}

	my $content = eval { decode_json $res->decoded_content };
	if ($@) {
		warn "Couldn't decode JSON: $@";
		$content = $res->decoded_content;
	}

	$self->_validate_id_token($content->{id_token});

	my $access_token = $content->{access_token};

	$self->access_token($access_token);
}

sub _validate_id_token {
	my ($self, $id_token) = @_;

	my ($_header, $_payload, $signature) = split /\./, $id_token;

	my $header = eval { decode_json(decode_base64 $_header)};
	die "Something wrong with JWT header. " if $@;

	my $payload = eval { decode_json(decode_base64 $_payload) };
	die "Something wrong with JWT payload." if $@;

	die "Wrong value: payload.iss" unless $payload->{iss} && $payload->{iss} eq "https://accounts.id.rakuten.co.jp/";
	die "Wrong value: payload.aud" unless $payload->{aud} && $payload->{aud} eq $self->key;
	die "Wrong value: payload.exp" unless $payload->{exp} && $payload->{exp} > time();
	die "Wrong value: payload.sub" unless $payload->{sub};

	$self->request_jwks;

	my @allowed_algs;
	push @allowed_algs, "RS256";
	@{ $self->jwks->{keys} }
	->foreach(sub {
		my $key = shift;
		push @allowed_algs, $key->{alg};
	});

	die "Wrong value: header.alg" unless grep { $_ eq $header->{alg} } @allowed_algs;

	$self->user_id($payload->{openid_id});
	$self->sub($payload->{sub});
}

sub request_jwks {
	my ($self) = @_;

	my $uri = URI->new($self->urls->{jwks});
	my $res = $self->ua->get($uri);

	my $content = eval { decode_json $res->decoded_content };
	if ($@) { die "Couldn't decode JWKS Document"; }

	die "Wrong value: jwks" unless ref $content eq "HASH";
	die "Wrong value: jwks.keys" unless $content->{keys} && ref $content->{keys} eq "ARRAY";

	@{ $content->{keys} }
	->foreach(sub {
		my $key = shift;
		for my $e (qw/kty alg use kid n e/) {
			die "Wrong value: jwks.keys.$e" unless $key->{$e};
		}
	});

	$self->jwks($content);
}

1;
