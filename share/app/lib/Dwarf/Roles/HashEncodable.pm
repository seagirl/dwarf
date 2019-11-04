package Dwarf::Roles::HashEncodable;
use Mouse::Role;
use Scalar::Util qw/blessed/;

sub as_hashref {
	my ($self) = @_;
	my @attrs = $self->meta->get_all_attributes;

	my %ret;
	for my $attr (@attrs) {
		my $key = $attr->{name};
		my $value = $self->$key;

		# 数字を強制
		if (defined $value && $attr->{isa} =~ /^(Int|Num)\??$/) {
			$value += 0;
		}

		if (ref $value eq 'ARRAY') {
			my @list;
			for my $element (@$value) {
				$element = $element->as_hashref
					if blessed($element) && $element->can('as_hashref');
				push @list, $element;
			}
			$value = \@list;
		}

		$value = $value->as_hashref if blessed($value) && $value->can('as_hashref');
		$ret{ $key } = $value if defined $value;
	}

	return \%ret;
}

1;