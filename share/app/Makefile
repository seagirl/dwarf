ENV=	  PATH=/usr/pgsql-9.4/bin:/usr/local/bin:/sbin:/usr/sbin:/usr/local/sbin:/bin:/usr/bin
PERL5LIB= local/lib/perl5
PWD=	  `pwd`

jenkins: test

test:
	env DWARF_TEST_LEVEL=0 prove -I${PERL5LIB} -rlv t

# carton を使わずに local に依存ライブラリを入れたい場合はこれを使う
perl5lib: local/bin/cpanm
	env ${ENV} local/bin/cpanm -l local -v --installdeps .
	chmod -R ug+rw local

# FreeBSD で Net::LibIDN がそのままビルドできないときはこれを使う
Net-LibIDN: local/bin/cpanm
	env ${ENV} local/bin/cpanm -L local Net::LibIDN --configure-args="--with-libidn-inc=/usr/local/include"

# carton を使って依存ライブラリを構築
carton: local/bin/carton
	env ${ENV} PERL5LIB=${PWD}/${PERL5LIB} local/bin/carton install
	chmod -R ug+rw local

# carton で cpanfile.snapshot を使って依存ライブラリを構築する場合はこれを使う
carton-deploy: local/bin/carton
	env ${ENV} PERL5LIB=${PWD}/${PERL5LIB} local/bin/carton install --deployment
	chmod -R ug+rw local

local/bin/carton: local/bin/cpanm
	env ${ENV} local/bin/cpanm -L local -v Carton

local/bin/cpanm:
	[ -d local/bin ] || mkdir -p local/bin
# http://xrl.us/cpanm は時々落ちてるのでリダイレクト先を指定
	[ -f local/bin/cpanm ] || curl -L http://github.com/miyagawa/cpanminus/raw/master/cpanm -o local/bin/cpanm
	chmod ug+rx local/bin/cpanm
