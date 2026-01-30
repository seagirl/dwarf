package Dwarf::SQLBuilder;
use Dwarf::Pragma;
use Dwarf::SQLBuilder::Query;
use Dwarf::SQLBuilder::NamedQuery;

sub new_query {
	my $self = shift;
	return Dwarf::SQLBuilder::Query->new->new_query(@_);
}

sub new_named_query {
	my $self = shift;
	return Dwarf::SQLBuilder::NamedQuery->new->new_query(@_);
}

1;
