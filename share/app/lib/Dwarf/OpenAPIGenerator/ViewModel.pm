package Dwarf::OpenAPIGenerator::ViewModel;
use Dwarf::Pragma;
use Dwarf::OpenAPIGenerator::Util qw/read_filehandle write_file_by_module_name get_ref/;
use Dwarf::Util qw/merge_hash/;
use Text::Xslate;

my $TYPE_MAP = {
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
	my $schemas = $data->{components}->{schemas};

	my %valueobjects;
	for my $module_name (keys %$schemas) {
		$valueobjects{ $module_name } //= {};

		my $schema = $schemas->{ $module_name };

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
			my $property = $schema->{properties}->{ $name } or next;
			my $type = $self->translate_type({ property => $property });

			push @properties, {
				name     => $name,
				isa      => $type,
				required => 1,
			};
		}

		# others
		for my $name (sort keys %{ $schema->{properties} }) {
			next if grep { $name eq $_ } @$required_properties;

			my $property = $schema->{properties}->{ $name } or next;
			my $type = $self->translate_type({ property => $property });

			push @properties, {
				name     => $name,
				isa      => $type,
				required => 0,
			};
		}

		$valueobjects{ $module_name }->{properties} = \@properties;
	}

	for my $module_name (sort keys %valueobjects) {
		$self->generate_module({
			module_name => $module_name,
			properties  => $valueobjects{ $module_name }->{properties},
		});
	}
}

sub resolve_allof {
	my ($self, $args) = @_;

	my $required = [];
	my $properties = {};

	for my $object (@{ $args->{allOf} }) {
		if ($object->{'$ref'}) {
			$object = get_ref($args->{data}, $object->{'$ref'});
		}

		push @$required, @{ $object->{required} } if ref $object->{required} eq 'ARRAY';

		$properties = merge_hash($properties, $object->{properties});
	}

	return {
		required   => $required,
		properties => $properties,
	};
}

sub translate_type {
	my ($self, $args) = @_;

	my $property = $args->{property} or die "property must be specified.";

	if ($property->{type}) {
		my $type = $TYPE_MAP->{ $property->{type} };

		if (not $type and $property->{title}) {
			$type = 'App::ViewModel::' . $property->{title};
		}

		$type //= 'Defined';

		if ($type eq 'ArrayRef' and $property->{items}) {
			my $subtype = $self->translate_type({ property => $property->{items} });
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

sub generate_module {
	my ($self, $args) = @_;

	my $module_name = $args->{module_name};
	my $prefix = 'lib/App/ViewModel/';

	my $content = $self->tx->render_string($self->template, {
		class_name => $module_name,
		properties => $args->{properties},
	});

	my $path = write_file_by_module_name($module_name, $prefix, $content);

	print "generated: " . $path . "\n";
}

1;

__DATA__
package App::ViewModel::<:$class_name:>;
use Mouse;

with qw/Dwarf::Roles::Validatable Dwarf::Roles::HashEncodable/;

: for $properties -> $p {
has <: $p.name :> => (is => 'ro', isa => '<: $p.isa :>'<: if $p.required { :>, required => 1<: } :>);
: }

no Mouse;
__PACKAGE__->meta->make_immutable;

1;
