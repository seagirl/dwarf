package Dwarf::OpenAPIGenerator;
use Dwarf::Pragma;
use Dwarf::OpenAPIGenerator::API;
use Dwarf::OpenAPIGenerator::ValueObject;
use File::Slurp qw/read_file/;
use JSON;

use Dwarf::Accessor qw/path data/;

sub new {
	my $class = shift;
	my $self = bless { @_ }, $class;
	$self->init;
	return $self;
}

sub init {
	my ($self) = @_;

	my $path = $self->path
		or  die 'path must be specified';

	my $json_str = read_file($path);
	my $data = decode_json($json_str);

	$self->data($data);
}

sub generate_api {
	my ($self) = @_;
	my $generator = Dwarf::OpenAPIGenerator::API->new;
	$generator->generate({ data => $self->data });
}

sub generate_valueobject {
	my ($self) = @_;
	my $generator = Dwarf::OpenAPIGenerator::ValueObject->new;
	$generator->generate({ data => $self->data });
}

1;