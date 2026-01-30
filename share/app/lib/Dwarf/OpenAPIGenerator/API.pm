package Dwarf::OpenAPIGenerator::API;
use Dwarf::Pragma;
use Dwarf::OpenAPIGenerator::Util qw/read_filehandle write_file_by_module_name get_ref/;
use Dwarf::Util qw/merge_hash encode_utf8/;
use Data::Dumper;
use JSON;
use String::CamelCase qw/camelize/;
use Text::Xslate;

my $TYPE_MAP = {
	'integer' => 'INT',
	'string'  => 'STR',
	'boolean' => 'UINT',
	'number'  => 'NUMBER',
	'date'    => 'DATE',
	'time'    => 'TIME',
	'json'    => 'JSON',
};

my $TYPE_MAP2 = {
	integer => 'Int',
	string  => 'Str',
	boolean => 'Bool',
	number  => 'Num',
	array   => 'ArrayRef',
};

use Dwarf::Accessor qw/tx template/;

sub _build_tx { Text::Xslate->new }
sub _build_template { read_filehandle(*DATA) }

sub new {
	my $class = shift;
	my $self = bless { @_ }, $class;
	return $self;
}

sub generate {
	my ($self, $args) = @_;

	my $data = $args->{data} or die "data must be specified.";
	my $paths = $data->{paths} or die "data must have paths.";

	print "================================================================================\n";
	print "!!!!!Add these into App::add_route method!!!!!\n\n";

	my %controllers;
	for my $path (sort keys %$paths) {
		my $module_name = $self->path_to_module_name({ path => $path });
		$controllers{ $module_name } //= {};

		if ($path =~ /{.+}/) {
			print '$self->router->connect(' . "'/api/v2" . $path . "'" . ', { controller => ' . "'App::Controller::Api::V2::" . $module_name . "' });\n";
		}

		for my $method (qw/get post put patch delete/) {
			if (exists $paths->{ $path }->{ $method }) {
				$controllers{ $module_name }->{ $method } = {};

				my $api = $paths->{ $path }->{ $method };
				$api->{security} //= [];

				$controllers{ $module_name }->{ $method }->{security} //= {};
				for my $security (@{ $api->{security} }) {
					if ($security->{cookieAuth}) {
						$controllers{ $module_name }->{ $method }->{security}->{cookieAuth} = $security->{cookieAuth};
					}
				}

				my @request_parameters = $self->parse_request({ api => $api, data => $data });
				$controllers{ $module_name }->{ $method }->{request_parameters} = \@request_parameters;

				my @response_properties = $self->parse_response({ api => $api, data => $data });
				$controllers{ $module_name }->{ $method }->{response_properties} = \@response_properties;

				my $example = { map { $_->{name} => $_->{example} } @response_properties };
				my $dumper = Data::Dumper->new([ $example ]);
				$dumper->Deepcopy(1);
				$dumper->Useperl(1);
				$dumper->Indent(1);
				$dumper->Sortkeys(1);
				$dumper->Pad('	');
				my $return_value = $dumper->Dump;
				$return_value =~ s/^	\$VAR1 = //;
				$return_value =~ s/  /	/g;
				$return_value =~ s/\n$//;
				$controllers{ $module_name }->{ $method }->{return_value} = $return_value;
			}
		}
	}

	print "================================================================================\n";

	for my $module_name (sort keys %controllers) {
		$self->generate_module({
			module_name => $module_name,
			methods     => $controllers{ $module_name },
		});
	}
}

sub parse_request {
	my ($self, $args) = @_;

	my $data = $args->{data} or die "data must be specified.";
	my $api = $args->{api} or die "api must be specified.";

	my @sources = @{ $api->{parameters} // [] };

	# Convert requestBody to parameters
	$api->{requestBody} //= {};
	$api->{requestBody}->{content} //= {};
	$api->{requestBody}->{content}->{'application/x-www-form-urlencoded'} //= {};
	$api->{requestBody}->{content}->{'application/x-www-form-urlencoded'}->{schema} //= {};

	my $schema = $api->{requestBody}->{content}->{'application/x-www-form-urlencoded'}->{schema};
	if ($schema->{'$ref'}) {
		$schema = get_ref($data, $schema->{'$ref'});
	}

	# 継承構造をフラットにする
	if ($schema->{allOf}) {
		my $merged = $self->resolve_allof({
			allOf => $schema->{allOf},
			data  => $data,
		});

		$schema->{required} = $merged->{required};
		$schema->{properties} = $merged->{properties};
	}

	my @required_properties = @{ $schema->{required} // [] };
	my %properties = %{ $schema->{properties} // {} };
	for my $key (sort keys %properties) {
		my $required = grep { $key eq $_ } @required_properties;
		push @sources, {
			name     => $key,
			required => $required,
			schema   => $properties{ $key },
		};
	}

	# Parse parameters
	my @parameters;
	for my $parameter (@sources) {
		if ($parameter->{'$ref'}) {
			$parameter = get_ref($data, $parameter->{'$ref'});
		}

		next unless $parameter->{name};

		my $default = $parameter->{schema}->{default};

		my $type = $self->translate_type({ schema => $parameter->{schema} });
		$type = $self->translate_type({ schema => { type => $parameter->{schema}->{format} } }) if $parameter->{schema}->{format};

		my @basic_rules;
		push @basic_rules, 'NOT_BLANK' if $parameter->{required} || defined $default;
		push @basic_rules, $type if $type ne '' and $type ne 'STR';

		my @extra_rules;
		push @extra_rules, [CHOICE => @{ $parameter->{schema}->{enum} }] if ref $parameter->{schema}->{enum} eq 'ARRAY';

		my $rules = '[';
		$rules .= "[DEFAULT => '" . $default . "'], " if defined $default;
		$rules .= 'qw/' . join(' ', @basic_rules) . '/';
		for my $er (@extra_rules) {
			my $key = shift @$er;
			$rules .= ', [';
			$rules .= "'" . $key . "' => qw/";
			$rules .= join(' ', @$er);
			$rules .= '/]';
		}
		$rules .= ']';

		push @parameters, {
			name  => $parameter->{name},
			rules => $rules,
		};
	}

	return @parameters;
}

sub parse_response {
	my ($self, $args) = @_;

	my $data = $args->{data} or die "data must be specified.";
	my $api = $args->{api} or die "api must be specified.";

	$api->{responses} //= {};
	$api->{responses}->{200} //= {};
	$api->{responses}->{200}->{content} //= {};
	$api->{responses}->{200}->{content}->{'application/json'} //= {};
	$api->{responses}->{200}->{content}->{'application/json'}->{schema} //= {};

	my $schema = $api->{responses}->{200}->{content}->{'application/json'}->{schema};
	if ($schema->{'$ref'}) {
		$schema = get_ref($data, $schema->{'$ref'});
	}

	# 継承構造をフラットにする
	if ($schema->{allOf}) {
		my $merged = $self->resolve_allof({
			allOf => $schema->{allOf},
			data  => $data,
		});

		$schema->{required} = $merged->{required};
		$schema->{properties} = $merged->{properties};
	}

	my $required_properties = $schema->{required} // [];

	my @properties;

	# required
	for my $name (@$required_properties) {
		next if $name eq 'result'; # result はスルー

		my $property = $schema->{properties}->{ $name } or next;
		my $type = $self->translate_type2({ property => $property });
		my $example = $self->get_example({
			property => $property,
			data     => $data,
		});

		push @properties, {
			name     => $name,
			type     => $type,
			example  => $example,
			required => 1,
		};
	}

	# others
	for my $name (sort keys %{ $schema->{properties} }) {
		next if grep { $name eq $_ } @$required_properties;

		my $property = $schema->{properties}->{ $name } or next;
		my $type = $self->translate_type2({ property => $property });
		my $example = $self->get_example({
			property => $property,
			data     => $data,
		});

		push @properties, {
			name     => $name,
			type     => $type,
			example  => $example,
			required => 0,
		};
	}

	return @properties;
}

sub path_to_module_name {
	my ($self, $args) = @_;

	my $path = $args->{path} or die "path must be specified.";
	$path =~ s/{.+?}/Detail/g;

	my @flagments =
		map { camelize($_) }
		grep { defined $_ and $_ ne '' }
		split '/', $path;

	my $module_name = join '::', @flagments;

	return $module_name;
}

sub translate_type {
	my ($self, $args) = @_;

	my $schema = $args->{schema} or die "schema must be specified.";

	if ($schema->{type}) {
		my $type = $TYPE_MAP->{ $schema->{type} } // '';
		return $type;
	}

	return '';
}

sub translate_type2 {
	my ($self, $args) = @_;

	my $property = $args->{property} or die "property must be specified.";

	if ($property->{type}) {
		my $type = $TYPE_MAP2->{ $property->{type} };

		if (not $type and $property->{title}) {
			$type = 'App::ViewModel::' . $property->{title};
		}

		$type //= 'Defined';

		if ($type eq 'ArrayRef' and $property->{items}) {
			my $subtype = $self->translate_type2({ property => $property->{items} });
			return $type . '[' . $subtype . ']';
		}

		return $type;
	}

	if ($property->{'$ref'}) {
		my $ref = $property->{'$ref'};
		$ref =~ s/#\/components\/schemas\//App::ViewModel::/;
		return $ref;
	}

	return 'Defined';
}

sub get_example {
	my ($self, $args) = @_;

	my $property = $args->{property} or die "property must be specified.";
	my $data = $args->{data} or die "data must be specified.";

	if ($property->{type}) {
		return encode_utf8 $property->{example} if defined $property->{example};
		return $property->{enum}->[0] if ref $property->{enum} eq 'ARRAY';
		return JSON::true if $property->{type} eq 'boolean';
		return 0 if $property->{type} eq 'integer' or $property->{type} eq 'number';

		if ($property->{type} eq 'array' and $property->{items}) {
			my $subtype = $self->get_example({
				property => $property->{items},
				data     => $data,
			});
			return [$subtype];
		}

		if ($property->{type} eq 'object' and $property->{properties}) {
			my $object = {};
			for my $key (sort keys %{ $property->{properties} }) {
				$property->{properties}->{ $key } or next;

				my $subtype = $self->get_example({
					property => $property->{properties}->{ $key },
					data     => $data,
				});
				$object->{ $key } = $subtype;
			}
			return $object;
		}

		return $property->{type};
	}

	if ($property->{'$ref'}) {
		my $ref = get_ref($data, $property->{'$ref'}) or next;
		return $self->get_example({
			property => $ref,
			data     => $data,
		});
	}

	return 'example';
}

sub resolve_allof {
	my ($self, $args) = @_;

	my $required = [];
	my $properties = {};

	for my $object (@{ $args->{allOf} }) {
		if ($object->{'$ref'}) {
			$object = get_ref($args->{data}, $object->{'$ref'});

			# allOf の再帰
			if ($object->{allOf}) {
				$object = $self->resolve_allof({
					allOf => $object->{allOf},
					data  => $args->{data},
				});
			}
		}

		push @$required, @{ $object->{required} } if ref $object->{required} eq 'ARRAY';

		$properties = merge_hash($properties, $object->{properties});
	}

	return {
		required   => $required,
		properties => $properties,
	};
}

sub generate_module {
	my ($self, $args) = @_;

	my $module_name = $args->{module_name};
	my $prefix = 'lib/App/Controller/Api/V2/';

	my $content = $self->tx->render_string($self->template, {
		class_name => $module_name,
		get        => $args->{methods}->{get},
		post       => $args->{methods}->{post},
		put        => $args->{methods}->{put},
		patch      => $args->{methods}->{patch},
		delete     => $args->{methods}->{delete},
	});

	my $path = write_file_by_module_name($module_name, $prefix, encode_utf8 $content);

	print "generated: " . $path . "\n";
}

1;

__DATA__
: macro render_request_parameters -> ($parameters) {
:	for $parameters -> $p {
				'<: $p.name :>' => <: $p.rules | raw :>,
:	}
: }
: macro render_response_properties -> ($properties) {
:	for $properties -> $p {
				'<: $p.name :>' => '<: $p.type :><: if !$p.required { :>?<: } :>',
:	}
: }
: macro render_return_value -> ($properties) {
:	for $properties -> $p {
		'<: $p.name :>' => <: $p.example | dump | raw :>,
:	}
: }
package App::Controller::Api::V2::<:$class_name:>;
use Dwarf::Pragma;
use parent 'App::Controller::ApiBase';
use Dwarf::DSL;
use Class::Method::Modifiers;

after will_dispatch => sub {
	for (method) {
: if $get {
		if (/GET/) {
:	if $get.security.cookieAuth {
			model('Auth')->has_session or e->NEED_TO_LOGIN;

:	}
			self->validate(
:	render_request_parameters($get.request_parameters)
			);
		}
: }
: if $post {
		if (/POST/) {
:	if $post.security.cookieAuth {
			model('Auth')->has_session or e->NEED_TO_LOGIN;

:	}
			self->validate(
:	render_request_parameters($post.request_parameters)
			);
		}
: }
: if $put {
		if (/PUT/) {
:	if $put.security.cookieAuth {
			model('Auth')->has_session or e->NEED_TO_LOGIN;

:	}
			self->validate(
:	render_request_parameters($put.request_parameters)
			);
		}
: }
: if $patch {
		if (/PATCH/) {
:	if $patch.security.cookieAuth {
			model('Auth')->has_session or e->NEED_TO_LOGIN;

:	}
			self->validate(
:	render_request_parameters($patch.request_parameters)
			);
		}
: }
: if $delete {
		if (/DELETE/) {
:	if $delete.security.cookieAuth {
			model('Auth')->has_session or e->NEED_TO_LOGIN;

:	}
			self->validate(
:	render_request_parameters($delete.request_parameters)
			);
		}
: }
	}
};

after did_dispatch => sub {
	for (method) {
: if $get {
		if (/GET/) {
			self->validate_response(
:	render_response_properties($get.response_properties)
			);
		}
: }
: if $post {
		if (/POST/) {
			self->validate_response(
:	render_response_properties($post.response_properties)
			);
		}
: }
: if $put {
		if (/PUT/) {
			self->validate_response(
:	render_response_properties($put.response_properties)
			);
		}
: }
: if $patch {
		if (/PATCH/) {
			self->validate_response(
:	render_response_properties($patch.response_properties)
			);
		}
: }
: if $delete {
		if (/DELETE/) {
			self->validate_response(
:	render_response_properties($delete.response_properties)
			);
		}
: }
	}
};

: if $get {
sub get {
	return <: $get.return_value | raw :>
}

: }
: if $post {
sub post {
	return <:$post.return_value | raw :>
}

: }
: if $put {
sub put {
	return <: $put.return_value | raw :>
}

: }
: if $patch {
sub patch {
	return <: $patch.return_value | raw :>
}

: }
: if $delete {
sub delete {
	return <: $delete.return_value | raw :>
}

: }
1;
