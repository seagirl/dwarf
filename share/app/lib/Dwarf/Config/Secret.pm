package Dwarf::Config::Secret;
use Dwarf::Pragma;

my $sequence = 0;

sub new {
	my ($class, $name) = @_;
	return bless { name => $name, seq => $sequence++ }, $class;
}

sub name { $_[0]->{name} }
sub seq  { $_[0]->{seq} }

1;
