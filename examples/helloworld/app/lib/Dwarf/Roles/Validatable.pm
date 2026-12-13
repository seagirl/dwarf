package Dwarf::Roles::Validatable;
use Mouse::Role;

sub validation_rules_for_attributes {
	my ($class) = @_;
	my @attrs = $class->meta->get_all_attributes;
	my %rules;
	for my $attr (@attrs) {
		my $rule = { isa => $attr->{isa} };
		$rule->{optional} = 1 unless $attr->{required};
		$rules{ $attr->{name} } = $rule;
	}
	return \%rules;
}

1;