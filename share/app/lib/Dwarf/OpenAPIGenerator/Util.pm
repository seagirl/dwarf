package Dwarf::OpenAPIGenerator::Util;
use Dwarf::Pragma;
use parent qw(Exporter);
use File::Path qw/make_path/;
use File::Slurp qw/write_file/;

our @EXPORT_OK = qw/
	read_filehandle
	write_file_by_module_name
	get_ref
/;

sub read_filehandle {
	my ($fh, $glue) = @_;
	$fh or die 'filehandle must be specified.';
	$glue //= '';
	my @body;
	for my $line (<$fh>) {
		push @body, $line;
	}
	return join $glue, @body;
}

sub write_file_by_module_name {
	my ($module_name, $prefix, $content) = @_;

	my @path = split(/::/, $module_name);

	make_path($prefix . join '/', @path[0..$#path-1]);

	my $path =  $prefix . join('/', @path) . '.pm';
	unlink $path if -e $path;
	write_file($path, $content);

	return $path;
}

sub get_ref {
	my ($data, $path) = @_;
	$path =~ s/#\///;
	my @flagments = split '/', $path;

	my $object = $data;
	for my $f (@flagments) {
		return unless $object->{ $f };
		$object = $object->{ $f };
	}

	return $object;
}