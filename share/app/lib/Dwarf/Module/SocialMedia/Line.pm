package Dwarf::Module::SocialMedia::Line;
use Dwarf::Pragma;
use parent 'Dwarf::Module';
use Dwarf::HTTP::Async;
use HTTP::Request::Common ();
use JSON;
use LWP::UserAgent;
use MIME::Base64 qw/decode_base64url encode_base64url/;
use Dwarf::Util qw/safe_decode_json encode_utf8/;
use Digest::SHA qw/hmac_sha256_base64/;
use URI::Escape;

use Data::Dumper;

use Dwarf::Accessor qw/
	ua urls
	key secret
	access_token
	user_id email name profile_image
	on_error
/;

sub init {
	my $self = shift;

	$self->{ua}       ||= LWP::UserAgent->new;

	$self->{urls} ||= {
		api           => 'https://api.line.me/v2',
		authorization => 'https://access.line.me/oauth2/v2.1/authorize',
		access_token  => 'https://api.line.me/oauth2/v2.1/token',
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
	die 'secret must be specified.' unless defined $self->secret;
	die "redirect_uri must be specified." unless defined $params{redirect_uri};
	die "scope must be specified." unless defined $params{scope};
	die "scope must be array." unless ref $params{scope} eq "ARRAY";

	$params{response_type}  = "code";
	$params{client_id}    ||= $self->key;
	$params{scope}          = join(" ", @{ $params{scope} });

	my $uri = URI->new($self->urls->{authorization});
	$uri->query_form(%params);

	return $uri;
}

sub request_access_token {
	my ($self, %params) = @_;

	die 'key must be specified.' unless defined $self->key;
	die 'secret must be specified.' unless defined $self->secret;
	die "redirect_uri must be specified." unless defined $params{redirect_uri};
	die "code must be specified." unless defined $params{code};

	$params{grant_type}      = "authorization_code";
	$params{client_id}     ||= $self->key;
	$params{client_secret} ||= $self->secret;

	my $uri = URI->new($self->urls->{access_token});

	my $res = $self->call($uri, "POST", \%params);
	$self->{access_token} = $res->{access_token};

	my $data = $self->decode_id_token($res->{id_token});
	$self->{email}         = $data->{email};
	$self->{name}          = $data->{name};
	$self->{profile_image} = $data->{picture};
}

sub request_profile {
	my ($self) = @_;

	die 'access_token must be specified.' unless defined $self->access_token;

	my $res = $self->call($self->{urls}->{api} . "/profile", "GET");
	$self->{user_id}       = $res->{userId};
	$self->{name}          = $res->{displayName};
	$self->{profile_image} = $res->{pictureUrl};
}

sub decode_id_token {
	my ($self, $id_token) = @_;

	my ($header, $payload, $signature) = split /\./, $id_token;

	my $alg = eval { decode_json(decode_base64url $header)->{alg} };
	die "Something wrong with JWT header. " if $@;

	my $data = eval { decode_json(decode_base64url $payload) };
	die "Something wrong with JWT payload." if $@;

	my $valid_signature;
	if ($alg eq "HS256") {
		$valid_signature = hmac_sha256_base64($header . "." . $payload, $self->secret);
		while (length($valid_signature) % 4) {
			$valid_signature .= "=";
		}

		$valid_signature = encode_base64url decode_base64url $valid_signature;
	}

	die "Something wrong with JWT header. Couldn't specify hash algorithm." unless $valid_signature;
	die "Invalid signature." unless $signature eq $valid_signature;

	die "Wrong value: payload.sub" unless $data->{sub};
	die "Wrong value: payload.iss" unless $data->{iss} && $data->{iss} eq "https://access.line.me";
	die "Wrong value: payload.aud" unless $data->{aud} && $data->{aud} eq $self->key;

	die "Wrong value: payload.exp" unless $data->{exp} && $data->{exp} > time();
	die "Wrong value: payload.iat" unless $data->{iat} && $data->{iat} <= time() && time() <= ($data->{iat} + 300);

	return $data;
}

sub _make_request {
	my ($self, $url, $method, $params) = @_;

	$method = uc $method;

	my $uri = URI->new($url);
	$uri->query_form(%{ $params }) if $method =~ /^(GET|DELETE)$/;

	my %data = %{ $params };

	if ($method eq 'MULTIPART_POST') {
		$method = 'POST';
		my $source = $params->{source};
		delete $params->{source};
		$uri->query_form(%{ $params });
		%data = (
			Content_Type => 'multipart/form-data',
			Content      => [ source => $source ],
		);
	} elsif ($method eq 'POST') {
		%data = (Content => $params)
	}

	no strict 'refs';
	my $req = &{"HTTP::Request::Common::$method"}($uri, %data);
	$req->header("Content-Length", 0) if $method eq 'DELETE';
	$req->header(Authorization => "Bearer " . ($self->access_token // ""));

	return $req;
}

sub call {
	my ($self, $url, $method, $params) = @_;
	$self->authorized;
	my $req = $self->_make_request($url, $method, $params);
	my $res = $self->ua->request($req);

	return $self->validate($res);
}

sub validate {
	my ($self, $res) = @_;
	my $content = eval { decode_json($res->decoded_content) };
	if ($@) {
		warn "Couldn't decode JSON: $@";
		$content = $res->decoded_content;
	}

	# TODO (Priority Low): check error status codes

	return $content;
}

1;
