#!/usr/bin/perl
# pdf-audio の文字の処理。pdf-audio.sh から呼ぶ。判断の要らない処理だけをここに置き、tests/pdf-audio.test.sh で確かめる。
# 使い方:
#   pdf-audio-text.pl has-text                              < 取り出した文字   文字があれば 0、なければ 1
#   pdf-audio-text.pl crop                                  < pdftotext -bbox-layout の出力   ページの横の柱を除いて取り出す範囲（pdftotext の -x -y -W -H）を出す。柱がなければ何も出さない
#   pdf-audio-text.pl clean                                 < 取り出した文字   ページ番号・柱・コード・図の文字を除く（改ページは残す）
#   pdf-audio-text.pl split <しおり> <出力先> <段> <書名> [飛ばす見出し]   < 整形した文字
#                                                         章ごとのファイル（001.txt …）を書き、「番号<TAB>題」を出す。飛ばす見出しは正規表現
#   pdf-audio-text.pl join                                  < 章の本文         行の途中の改行をつなぐ
#   pdf-audio-text.pl dict [辞書]...                         < 文字             「表記<TAB>読み」の辞書で置き換える
#   pdf-audio-text.pl ffmeta <書名> <著者>                  < 「題<TAB>ミリ秒」 ffmpeg の章の印（FFMETADATA）を出す
#   pdf-audio-text.pl script [--no-sentence-check] [辞書]... < 対話の台本   台本（「話し手<TAB>発言」）を確かめ、発言に辞書を当てて出す。
#                                                         --no-sentence-check なら1文の長さを確かめない（Gemini は長い文を断らない）
#   pdf-audio-text.pl chars                                 < script の出力   発言の字数を合わせて出す
#   pdf-audio-text.pl tts-requests <出力先> <A の声> <B の声>  < script の出力   発言ごとの text:synthesize のリクエスト（0001.json …）を書き、件数を出す
#   pdf-audio-text.pl gemini-requests <出力先> <モデル> <A の声> <B の声> <話し方の指示のファイル>  < script の出力
#                                                         Gemini の2人の会話の Cloud TTS の text:synthesize のリクエスト（0001.json …）を、
#                                                         発言の切れ目で約3,600 バイトずつに分けて書き、件数を出す
#   pdf-audio-text.pl generate-requests <出力先> <A の声> <B の声> <話し方の指示のファイル>  < script の出力
#                                                         同じく、Agent Platform の generateContent のリクエストを書き、件数を出す
#   pdf-audio-text.pl tts-audio <出力の .wav>               < text:synthesize の応答   音声（audioContent）を戻して書く
#   pdf-audio-text.pl generate-audio <出力の .wav>          < generateContent の応答   音声（inlineData）を戻して書き、
#                                                         使用量（「入力<TAB>出力<TAB>うち音声」のトークン）を <出力>.usage に書く
# 話し方の指示のファイルは、全体の指示の文か、話し手ごとの「A<TAB>指示」「B<TAB>指示」の行
#   pdf-audio-text.pl concat-list <件数> <間の無音>                             発言（0001.wav …）の間に無音をはさんだ ffmpeg の concat の一覧を出す
# しおりは「ページ<TAB>段<TAB>題」の行（outline.swift が出す）。改ページは pdftotext が出す \f。
use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));
use Encode qw(decode);
use JSON::PP ();
use MIME::Base64 qw(decode_base64);
use List::Util qw(max min);
use POSIX ();

my $CODE_MARK = '（コードは省略）';
my $MAX_SENTENCE = 100;    # 対話の台本の1文の字数の上限
my $GEMINI_MAX_TEXT   = 3600;    # Gemini の1回のリクエストの発言の文字の上限（バイト）。API の上限 4,000 バイトより少し小さくする
my $GEMINI_MAX_PROMPT = 4000;    # Gemini の話し方の指示の上限（バイト）
my %SPEAKER = (A => "Host", B => "Guest");    # 台本の話し手と、Gemini に渡す話し手の名前

my $cmd = shift @ARGV // '';
if    ($cmd eq 'has-text') { exit(has_text(slurp()) ? 0 : 1) }
elsif ($cmd eq 'clean')    { print clean(slurp()) }
elsif ($cmd eq 'crop')     { print crop_args(slurp()) }
elsif ($cmd eq 'split')    { split_chapters(@ARGV) }
elsif ($cmd eq 'join')     { print join_lines(slurp()) }
elsif ($cmd eq 'dict')     { print apply_dict(slurp(), @ARGV) }
elsif ($cmd eq 'ffmeta')   { print ffmeta(slurp(), @ARGV) }
elsif ($cmd eq 'script')   { print dialogue_script(slurp(), @ARGV) }
elsif ($cmd eq 'tts-requests') { print tts_requests(slurp(), @ARGV), "\n" }
elsif ($cmd eq 'gemini-requests') { print gemini_requests(slurp(), @ARGV), "\n" }
elsif ($cmd eq 'generate-requests') { print generate_requests(slurp(), @ARGV), "\n" }
elsif ($cmd eq 'generate-audio') { generate_audio(@ARGV) }
elsif ($cmd eq 'chars')        { print chars(slurp()), "\n" }
elsif ($cmd eq 'tts-audio')    { tts_audio(@ARGV) }
elsif ($cmd eq 'concat-list')  { print concat_list(@ARGV) }
else {
    print STDERR "使い方: pdf-audio-text.pl has-text|crop|clean|split|join|dict|ffmeta|script|chars|tts-requests|gemini-requests|generate-requests|tts-audio|generate-audio|concat-list ...\n";
    exit 2;
}

sub slurp {
    local $/;
    my $s = <STDIN>;
    return $s // '';
}

# ページあたり20文字（空白を除く）に届かなければ、文字のない PDF（画像だけ）とみなす
sub has_text {
    my ($s) = @_;
    my $pages = () = $s =~ /\f/g;
    $pages = 1 if $pages < 1;
    (my $chars = $s) =~ s/\s+//g;
    return length($chars) >= 20 * $pages;
}

# --- crop ----------------------------------------------------------------

# ページの横（本文の左右の外）に柱（章の見出しなど）がある本では、pdftotext が柱の隣の本文の行を柱と一緒に
# ページの終わりに回すので、行の順が崩れ、節の終わりの段落が次の節に入ってしまう。柱を除いた範囲だけを取り出せば崩れない。
# 柱は、3ページ以上に出る40文字以下の行（端の数字と空白を除いて同じ）。そのうち、本文の行の左端の下から5%より左、
# 右端の上から5%より右にあるものを横の柱とみなす。範囲の端が本文の行にかかるときは、範囲を出さない（今までどおり全体を取り出す）
sub crop_args {
    my ($s) = @_;
    my ($width, $height, $page) = (0, 0, 0);
    my @lines;    # [ページ, xMin, xMax, 柱の比べ方の文字]
    while ($s =~ /<page\b([^>]*)>(.*?)<\/page>/gs) {
        my ($attr, $body) = ($1, $2);
        $page++;
        my ($w) = $attr =~ /\bwidth="([\d.]+)"/;
        my ($h) = $attr =~ /\bheight="([\d.]+)"/;
        $width  = $w if defined $w && $w > $width;
        $height = $h if defined $h && $h > $height;
        while ($body =~ /<line\b([^>]*)>(.*?)<\/line>/gs) {
            my ($la, $inner) = ($1, $2);
            my ($x0) = $la =~ /\bxMin="([\d.]+)"/;
            my ($x1) = $la =~ /\bxMax="([\d.]+)"/;
            next unless defined $x0 && defined $x1;
            my $t = join '', $inner =~ />([^<]*)<\/word>/g;
            push @lines, [ $page, $x0, $x1, head_key(unescape_html($t)) ];
        }
    }
    return '' unless @lines && $width > 0 && $height > 0;

    my %pages_of;
    $pages_of{ $_->[3] }{ $_->[0] } = 1 for grep { $_->[3] ne '' && length($_->[3]) <= 40 } @lines;
    my %head = map { $_ => 1 } grep { keys %{ $pages_of{$_} } >= 3 } keys %pages_of;
    my @body = grep { $_->[3] ne '' && !$head{ $_->[3] } } @lines;
    return '' unless @body && %head;

    my @x0 = sort { $a <=> $b } map { $_->[1] } @body;
    my @x1 = sort { $a <=> $b } map { $_->[2] } @body;
    my $body_left  = $x0[ int($#x0 * 0.05) ];
    my $body_right = $x1[ int($#x1 * 0.95) ];
    my @left  = grep { $head{ $_->[3] } && $_->[2] <= $body_left } @lines;
    my @right = grep { $head{ $_->[3] } && $_->[1] >= $body_right } @lines;
    return '' unless @left || @right;

    my $x = @left ? int(max(map { $_->[2] } @left)) + 1 : 0;
    my $r = @right ? int(min(map { $_->[1] } @right)) : POSIX::ceil($width);
    return '' if grep { ($_->[1] < $x && $_->[2] > $x) || ($_->[1] < $r && $_->[2] > $r) } @body;
    return sprintf "-x %d -y 0 -W %d -H %d\n", $x, $r - $x, POSIX::ceil($height);
}

sub unescape_html {
    my ($t) = @_;
    my %ent = (amp => '&', lt => '<', gt => '>', quot => '"', apos => "'");
    $t =~ s/&(amp|lt|gt|quot|apos);/$ent{$1}/g;
    $t =~ s/&#x([0-9a-fA-F]+);/chr(hex $1)/ge;
    $t =~ s/&#(\d+);/chr($1)/ge;
    return $t;
}

# 柱を比べるときの文字。端の数字（ページ番号）と空白を除く
sub head_key {
    (my $k = $_[0]) =~ s/^[\d\s]+|[\d\s]+$//g;
    $k =~ s/\s+//g;
    return $k;
}

# --- clean ---------------------------------------------------------------

sub clean {
    my ($s) = @_;
    my @pages = split /\f/, $s, -1;
    my $last = pop @pages;    # 最後の \f のあと（ふつうは空）
    push @pages, $last if defined $last && $last =~ /\S/;
    my @lines = map { [ split /\n/, $_ ] } @pages;

    @lines = map { [ grep { !is_page_number($_) } @$_ ] } @lines;
    @lines = strip_running_heads(@lines);
    @lines = map { [ drop_figure_text(replace_code(@$_)) ] } @lines;

    my $out = join "\f", map { join("\n", @$_) . "\n" } @lines;
    $out .= "\f" if @lines && $s =~ /\f\s*\z/;
    return $out;
}

sub is_page_number {
    my ($l) = @_;
    return $l =~ /^\s*[-–—]?\s*(\d+|[ivxlcIVXLC]+)\s*[-–—]?\s*$/ || $l =~ /^\s*\d+\s*\/\s*\d+\s*$/;
}

# 各ページの先頭と末尾の2行のうち、端の数字（ページ番号）と空白を除いて同じ行が3ページ以上に出るものを柱とみなして除く。
# 柱は短いので、40文字を超える行は柱としない。取り出しで柱が本文の間に入ることがあるので、端から5行までを見る
sub strip_running_heads {
    my @pages = @_;
    my $key = \&head_key;
    my %count;
    for my $p (@pages) {
        my %seen;
        $seen{ $key->($_) } = 1 for edge_lines($p);
        $count{$_}++ for grep { $_ ne '' && length($_) <= 40 } keys %seen;
    }
    my %head = map { $_ => 1 } grep { $count{$_} >= 3 } keys %count;
    return @pages unless %head;
    my @out;
    for my $p (@pages) {
        my @l = @$p;
        my %edge = map { $_ => 1 } edge_indices(@l);
        push @out, [ map { $l[$_] } grep { !($edge{$_} && $head{ $key->($l[$_]) }) } 0 .. $#l ];
    }
    return @out;
}

sub edge_lines {
    my ($p) = @_;
    return map { $p->[$_] } edge_indices(@$p);
}

# 空でない行のうち、先頭の5行と末尾の5行の位置
sub edge_indices {
    my @l = @_;
    my @idx = grep { $l[$_] =~ /\S/ } 0 .. $#l;
    return @idx if @idx <= 10;
    return @idx[ 0 .. 4, $#idx - 4 .. $#idx ];
}

# 英数字と記号だけで、コードらしい記号かキーワードがある行。$ で始まるコマンドの行
sub is_code_line {
    my ($l) = @_;
    return 1 if $l =~ /^\s*\$\s+\S/;
    return 0 if $l =~ /[^\x00-\x7f]/;
    return 0 unless $l =~ /\S/;
    return 1 if $l =~ /[{};=<>\[\]]|\(\)|\w\(|->|=>|:=/;
    return 1 if $l =~ /^\s*(import|from|def|func|class|return|package|var|let|const|fn|pub|use|end|else|elif|fi|done|SELECT|INSERT|UPDATE|DELETE|CREATE)\b/;
    return 0;
}

# コードの中でだけコードとみなす行（空行とコメントの行）
sub is_weak_code_line {
    my ($l) = @_;
    return $l !~ /\S/ || $l =~ m{^\s*(#|//|/\*|\*|--)};
}

sub replace_code {
    my @l = @_;
    my @out;
    my $i = 0;
    while ($i < @l) {
        if (is_code_line($l[$i])) {
            my $j = $i;
            my $end = $i;
            while (++$j < @l) {
                if    (is_code_line($l[$j]))      { $end = $j }
                elsif (!is_weak_code_line($l[$j])) { last }
            }
            push @out, $CODE_MARK;
            $i = $end + 1;
        } else {
            push @out, $l[$i++];
        }
    }
    return @out;
}

# 10文字以下で、文の終わりでも箇条書きでもない行が4行以上続くものを、図表の中の文字とみなして除く
sub is_short_fragment {
    my ($l) = @_;
    (my $t = $l) =~ s/^\s+|\s+$//g;
    return 0 if $t eq '' || $t eq $CODE_MARK;
    return 0 if length($t) > 10;
    return 0 if $t =~ /[。．.！？!?]$/;
    return 0 if $t =~ /^([・•●○■□◆◇▪\-*]|\d+[.)．）]|[（(]\d+[)）])/;
    return 1;
}

# 間の空行は続きとみなす（表の中の文字は空行をはさんで出ることが多い）
sub drop_figure_text {
    my @l = @_;
    my @out;
    my $i = 0;
    while ($i < @l) {
        unless (is_short_fragment($l[$i])) {
            push @out, $l[$i++];
            next;
        }
        my ($j, $end, $n) = ($i, $i, 0);
        while ($j < @l) {
            if    (is_short_fragment($l[$j])) { $end = $j; $n++ }
            elsif ($l[$j] =~ /\S/)            { last }
            $j++;
        }
        push @out, @l[ $i .. $end ] if $n < 4;
        $i = $end + 1;
    }
    return @out;
}

# --- join ----------------------------------------------------------------

# 文の終わりで終わる行のあとで区切る。段落のはじめにある、ほかの行（多くの行の長さ）の半分より短い行は、
# 見出しとみなして句点を足して区切る。ただし、かっこで始まる行やかっこが閉じていない行は、取り出しで切れた行とみなしてつなぐ
sub join_lines {
    my ($s) = @_;
    $s =~ s/\f//g;
    my @lines = map { s/^\s+|\s+$//gr } split /\n/, $s;
    my @lens = sort { $a <=> $b } map {length} grep { $_ ne '' && $_ ne $CODE_MARK } @lines;
    my $typical = @lens ? $lens[ int(@lens * 0.8) < @lens ? int(@lens * 0.8) : $#lens ] : 0;

    my @paras;
    my $cur = '';
    my $flush = sub { push @paras, $cur if $cur ne ''; $cur = '' };
    for my $l (@lines) {
        if ($l eq '') { $flush->(); next }
        if ($l eq $CODE_MARK) { $flush->(); push @paras, $l; next }
        my $starts = $cur eq '';
        if ($starts) {
            $cur = $l;
        } elsif ($cur =~ /[A-Za-z0-9]$/ && $l =~ /^[A-Za-z0-9]/) {
            $cur .= " $l";
        } else {
            $cur .= $l;
        }
        if ($l =~ /[。．！？!?」』）)]$/) {
            $flush->();
        } elsif ($starts && is_heading($l, $typical)) {
            $cur .= '。';
            $flush->();
        }
    }
    $flush->();
    return join('', map {"$_\n"} @paras);
}

sub is_heading {
    my ($l, $typical) = @_;
    return 0 unless length($l) < $typical * 0.5;
    return 0 if $l =~ /[、，,:：]$/;
    return 0 if $l =~ /^[「『（(【〈《“]/;
    for my $pair (['「', '」'], ['『', '』'], ['（', '）'], ['(', ')']) {
        my ($o, $c) = @$pair;
        my $open  = () = $l =~ /\Q$o\E/g;
        my $close = () = $l =~ /\Q$c\E/g;
        return 0 if $open != $close;
    }
    return 1;
}

# --- dict ----------------------------------------------------------------

sub apply_dict {
    my ($s, @files) = @_;
    my %dict;
    for my $f (@files) {
        next unless defined $f;
        open my $fh, '<:encoding(UTF-8)', $f or die "辞書を開けません: $f\n";
        while (my $line = <$fh>) {
            chomp $line;
            $line =~ s/\r$//;
            next if $line =~ /^\s*(#|$)/;
            my ($from, $to) = split /\t/, $line, 2;
            next unless defined $to && $from ne '';
            $dict{$from} = $to;
        }
        close $fh;
    }
    return $s unless %dict;
    my $re = join '|', map {quotemeta} sort { length($b) <=> length($a) || $a cmp $b } keys %dict;
    $s =~ s/($re)/$dict{$1}/g;
    return $s;
}

# --- split ---------------------------------------------------------------

sub split_chapters {
    my ($outline_file, $outdir, $level, $title, $skip) = @_;
    ($title, $skip) = map { defined $_ ? decode('UTF-8', $_) : $_ } ($title, $skip);
    die "使い方: pdf-audio-text.pl split <しおり> <出力先> <段> <書名> [飛ばす見出しの正規表現]\n" unless defined $title;
    my $skip_re = defined $skip && $skip ne '' ? qr/$skip/ : undef;
    my @pages = split /\f/, slurp(), -1;
    pop @pages if @pages && $pages[-1] !~ /\S/;

    my @marks;    # [ページ（1から）, 題]
    open my $fh, '<:encoding(UTF-8)', $outline_file or die "しおりを開けません: $outline_file\n";
    while (my $line = <$fh>) {
        chomp $line;
        my ($page, $lv, $t) = split /\t/, $line, 3;
        next unless defined $t && $page =~ /^\d+$/ && $lv =~ /^\d+$/ && $lv <= $level;
        next if @marks && $page < $marks[-1][0];
        push @marks, [ $page, $t ];
    }
    close $fh;
    @marks = ([ 1, $title ]) unless @marks;
    unshift @marks, [ 1, '前付け' ] if $marks[0][0] > 1;

    # 全ページの行を1列に並べ、各章の始まりの位置を決める。
    # 章のはじめのページに題と同じ行（空白を除いて）があれば、そこから始める（ページの途中で始まる章のため）。
    # 同じページから始まるしおりは、前の章の始まりより後ろに題の行があるときだけ別の章にし、なければ前の章にまとめる
    my @flat;    # [ページの位置（0から）, 行]
    for my $p (0 .. $#pages) {
        push @flat, [ $p, $_ ] for split /\n/, $pages[$p];
    }
    my $key = sub { return $_[0] =~ s/\s+//gr };
    # 位置 $i から始まる見出しが題と同じ（空白を除いて）なら、見出しの最後の行の位置を返す。
    # 見出しが「補講」と「2-5. …」のように複数行（間の空行は飛ばす。3行まで）に分かれていても、つないで比べる
    my $heading = sub {
        my ($i, $t) = @_;
        my $want = $key->($t);
        return undef if $want eq '' || $i > $#flat || $flat[$i][1] !~ /\S/;
        my ($got, $n) = ('', 0);
        for my $j ($i .. $#flat) {
            last if $flat[$j][0] != $flat[$i][0];
            next if $flat[$j][1] !~ /\S/;
            $got .= $key->($flat[$j][1]);
            return $j if $got eq $want;
            last if ++$n >= 3 || index($want, $got) != 0;
        }
        return undef;
    };
    my (@kept, @start);
    for my $m (@marks) {
        my $same = @kept && $kept[-1][0] == $m->[0];
        my @on_page = grep { $flat[$_][0] == $m->[0] - 1 } 0 .. $#flat;
        my ($hit) = grep { (!$same || $_ > $start[-1]) && defined $heading->($_, $m->[1]) } @on_page;
        next if $same && !defined $hit;
        my $first = @on_page ? $on_page[0] : (grep { $flat[$_][0] >= $m->[0] - 1 } 0 .. $#flat)[0];
        push @kept,  $m;
        push @start, $hit // $first // scalar @flat;
    }
    @marks = @kept;

    mkdir $outdir unless -d $outdir;
    unlink glob("$outdir/*.txt");
    my $count = 0;
    for my $i (0 .. $#marks) {
        # 飛ばす見出し（表紙・目次など）の章は、そのページごと作らない
        next if $skip_re && $marks[$i][1] =~ $skip_re;
        my $from = $start[$i];
        my $to   = $i < $#marks ? $start[ $i + 1 ] - 1 : $#flat;
        my @lines = $from <= $to ? @flat[ $from .. $to ] : ();
        # 章のはじめの見出し（複数行のこともある）が題と同じなら除く。題として読むので2度読まない
        my ($firstl) = grep { $lines[$_][1] =~ /\S/ } 0 .. $#lines;
        if (defined $firstl) {
            my $last = $heading->($from + $firstl, $marks[$i][1]);
            splice @lines, $firstl, $last - $from - $firstl + 1 if defined $last && $last <= $to;
        }
        my $body = '';
        for my $k (0 .. $#lines) {
            $body .= "\n" . ($k > 0 && $lines[$k][0] != $lines[ $k - 1 ][0] ? "\f" : '') . $lines[$k][1];
        }
        my $n = sprintf '%03d', ++$count;
        open my $out, '>:encoding(UTF-8)', "$outdir/$n.txt" or die "書けません: $outdir/$n.txt\n";
        print $out $marks[$i][1], $body, "\n";
        close $out;
        print "$n\t$marks[$i][1]\n";
    }
}

# --- ffmeta --------------------------------------------------------------

sub ffescape { return $_[0] =~ s/([=;#\\\n])/\\$1/gr }

sub ffmeta {
    my ($s, $title, $artist) = @_;
    ($title, $artist) = map { defined $_ ? decode('UTF-8', $_) : $_ } ($title, $artist);
    my $out = ";FFMETADATA1\n";
    $out .= 'title=' . ffescape($title) . "\nalbum=" . ffescape($title) . "\n" if defined $title && $title ne '';
    $out .= 'artist=' . ffescape($artist) . "\n" if defined $artist && $artist ne '';
    $out .= "genre=Audiobook\n";
    my $start = 0;
    for my $line (split /\n/, $s) {
        my ($t, $ms) = split /\t/, $line, 2;
        next unless defined $ms && $ms =~ /^\d+$/;
        my $end = $start + $ms;
        $out .= "[CHAPTER]\nTIMEBASE=1/1000\nSTART=$start\nEND=$end\ntitle=" . ffescape($t) . "\n";
        $start = $end;
    }
    return $out;
}

# --- 対話 ----------------------------------------------------------------
# 台本は「話し手<TAB>発言」の行。話し手は A（解説役）か B（聞き手役）。空行と # で始まる行は読まない

sub dialogue_script {
    my ($s, @dicts) = @_;
    my $check = 1;
    if (@dicts && $dicts[0] eq '--no-sentence-check') {
        shift @dicts;
        $check = 0;
    }
    my $out = '';
    my $n   = 0;
    for my $line (split /\n/, $s) {
        $n++;
        $line =~ s/\s+$//;
        next if $line =~ /^\s*(#|$)/;
        my ($who, $said) = split /\t/, $line, 2;
        fail("台本の${n}行目: 話し手は A か B にしてください: $line\n") unless $who =~ /^[AB]$/;
        $said = '' unless defined $said;
        $said =~ s/^\s+//;
        fail("台本の${n}行目: 発言が空です\n") if $said eq '';
        # Chirp 3 HD は長い文を断る（上限は読みの長さで決まり、数字が多いと短い文でも断られる）。明らかに長い文はここで止める
        for my $sentence ($check ? split(/(?<=[。．！？!?])/, $said) : ()) {
            fail("台本の${n}行目: 文が長すぎます（" . length($sentence) . "字）。「。」で${MAX_SENTENCE}字までの文に分けてください: $sentence\n")
                if length($sentence) > $MAX_SENTENCE;
        }
        $said =~ s/\t/ /g;
        $out .= "$who\t" . apply_dict($said, @dicts) . "\n";
    }
    return $out;
}

sub tts_requests {
    my ($s, $outdir, $voice_a, $voice_b) = @_;
    fail("使い方: tts-requests <出力先> <A の声> <B の声>\n") unless defined $voice_b;
    ($voice_a, $voice_b) = map { decode("UTF-8", $_) } ($voice_a, $voice_b);    # 出力先はバイト列のまま開く
    my %voice = (A => $voice_a, B => $voice_b);
    mkdir $outdir unless -d $outdir;
    my $json = JSON::PP->new->utf8->canonical;
    my $count = 0;
    for my $line (split /\n/, $s) {
        my ($who, $said) = split /\t/, $line, 2;
        next unless defined $said && $voice{$who};
        # 声の名前の頭（ja-JP-Chirp3-HD-Charon の ja-JP）が言語
        my ($lang) = $voice{$who} =~ /^([a-z]{2,3}-[A-Z]{2})-/;
        fail("声の名前から言語を取れません: $voice{$who}\n") unless $lang;
        my $req = {
            input       => { text => $said },
            voice       => { languageCode => $lang, name => $voice{$who} },
            audioConfig => { audioEncoding => 'LINEAR16', sampleRateHertz => 24000 },
        };
        my $f = sprintf '%s/%04d.json', $outdir, ++$count;
        open my $fh, '>:raw', $f or fail("書けません: $f\n");
        print $fh $json->encode($req);
        close $fh;
    }
    return $count;
}

# 話し方の指示のファイルを読む。<ファイル>。全体の文（Cloud TTS の prompt）、A の指示、B の指示を返す。
# 「A<TAB>指示」「B<TAB>指示」の行があれば話し手ごとの指示にし、なければファイル全体を両方の指示にする
sub read_styles {
    my ($file) = @_;
    open my $pf, '<:encoding(UTF-8)', $file or fail("話し方の指示のファイルを開けません: $file\n");
    my $text = do { local $/; <$pf> } // '';
    close $pf;
    $text =~ s/^\s+|\s+$//g;
    my %by;
    for my $line (split /\n/, $text) {
        $by{$1} = $2 =~ s/\s+$//r if $line =~ /^([AB])\t(.*)$/;
    }
    my ($prompt, $a, $b);
    if (%by) {
        $a = $by{A} // '';
        $b = $by{B} // '';
        $prompt = join "\n", ($a ne '' ? "Host（解説役）: $a" : ()), ($b ne '' ? "Guest（聞き手役）: $b" : ());
    } else {
        $prompt = $text;
        ($a = $text) =~ s/\s*\n\s*/ /g;
        $b = $a;
    }
    fail("話し方の指示が長すぎます（" . bytes_of($prompt) . " バイト。${GEMINI_MAX_PROMPT} バイトまで）: $file\n")
        if bytes_of($prompt) > $GEMINI_MAX_PROMPT;
    return ($prompt, $a, $b);
}

# 2人の会話を、1回の上限（発言の文字 4,000 バイト、出力 約655秒）に収まるよう、発言の切れ目で約3,600 バイトずつに分ける。
# 3,600 バイトでおよそ190秒の音声になる。まとまりごとに [{ who => A|B, text => 発言 }, …] を返す
sub chunk_turns {
    my ($s) = @_;
    my (@chunks, $size);
    my $nth = 0;
    for my $line (split /\n/, $s) {
        my ($who, $said) = split /\t/, $line, 2;
        next unless defined $said && $who =~ /^[AB]$/;
        $nth++;
        my $b = bytes_of($said);
        fail("${nth}番目の発言が長すぎます（${b} バイト。${GEMINI_MAX_TEXT} バイトまで）。B の相づちをはさんで分けてください\n")
            if $b > $GEMINI_MAX_TEXT;
        if (!@chunks || $size + $b > $GEMINI_MAX_TEXT) {
            push @chunks, [];
            $size = 0;
        }
        push @{ $chunks[-1] }, { who => $who, text => $said };
        $size += $b;
    }
    return @chunks;
}

# リクエストを 0001.json … に書き、件数を返す。<出力先> <リクエスト>...
sub write_requests {
    my ($outdir, @reqs) = @_;
    mkdir $outdir unless -d $outdir;
    my $json = JSON::PP->new->utf8->canonical;
    my $count = 0;
    for my $req (@reqs) {
        my $f = sprintf '%s/%04d.json', $outdir, ++$count;
        open my $fh, '>:raw', $f or fail("書けません: $f\n");
        print $fh $json->encode($req);
        close $fh;
    }
    return $count;
}

# Cloud TTS の Gemini の音声モデル（gemini-3.1-flash-tts-preview など）に、2人の会話をまとめて頼む
sub gemini_requests {
    my ($s, $outdir, $model, $voice_a, $voice_b, $prompt_file) = @_;
    fail("使い方: gemini-requests <出力先> <モデル> <A の声> <B の声> <話し方の指示のファイル>\n") unless defined $prompt_file;
    ($model, $voice_a, $voice_b) = map { decode('UTF-8', $_) } ($model, $voice_a, $voice_b);
    my ($prompt) = read_styles($prompt_file);
    my @reqs = map {
        my $turns = [ map { +{ speaker => $SPEAKER{ $_->{who} }, text => $_->{text} } } @$_ ];
        +{
            input => { prompt => $prompt, multiSpeakerMarkup => { turns => $turns } },
            voice => {
                languageCode            => 'ja-JP',
                modelName               => $model,
                multiSpeakerVoiceConfig => {
                    speakerVoiceConfigs => [
                        { speakerAlias => 'Host',  speakerId => $voice_a },
                        { speakerAlias => 'Guest', speakerId => $voice_b },
                    ],
                },
            },
            audioConfig => { audioEncoding => 'LINEAR16', sampleRateHertz => 24000 },
        }
    } chunk_turns($s);
    return write_requests($outdir, @reqs);
}

# Agent Platform の generateContent で、Gemini の音声モデル（gemini-3.8-flash-lite-tts など）に2人の会話をまとめて頼む。
# モデルは URL で渡すので、リクエストには入れない。会話全体の指示の欄はないので、話し方の指示は発言ごとの style に入れる。
# 応答は既定の WAV（24000Hz）。temperature などの生成の値は送らない
sub generate_requests {
    my ($s, $outdir, $voice_a, $voice_b, $prompt_file) = @_;
    fail("使い方: generate-requests <出力先> <A の声> <B の声> <話し方の指示のファイル>\n") unless defined $prompt_file;
    ($voice_a, $voice_b) = map { decode('UTF-8', $_) } ($voice_a, $voice_b);
    my (undef, $style_a, $style_b) = read_styles($prompt_file);
    my %style = (A => $style_a, B => $style_b);
    my @reqs = map {
        my $parts = [
            map {
                my $meta = { speaker => $SPEAKER{ $_->{who} } };
                $meta->{style} = $style{ $_->{who} } if $style{ $_->{who} } ne '';
                +{ text => $_->{text}, speechMetadata => $meta }
            } @$_
        ];
        +{
            contents         => [ { role => 'user', parts => $parts } ],
            generationConfig => {
                responseModalities => ['AUDIO'],
                speechConfig       => {
                    multiSpeakerVoiceConfig => {
                        speakerVoiceConfigs => [
                            { speaker => 'Host',  voiceConfig => { voice => $voice_a } },
                            { speaker => 'Guest', voiceConfig => { voice => $voice_b } },
                        ],
                    },
                },
            },
        }
    } chunk_turns($s);
    return write_requests($outdir, @reqs);
}

sub bytes_of { return length Encode::encode('UTF-8', $_[0]) }

# 発言の字数の合計（使用量の見積もりに使う）
sub chars {
    my ($s) = @_;
    my $n = 0;
    for my $line (split /\n/, $s) {
        my ($who, $said) = split /\t/, $line, 2;
        $n += length $said if defined $said && $who =~ /^[AB]$/;
    }
    return $n;
}

sub tts_audio {
    my ($out) = @_;
    fail("使い方: tts-audio <出力の .wav>\n") unless defined $out;
    binmode STDIN, ':raw';
    local $/;
    my $raw = <STDIN> // '';
    my $res = eval { JSON::PP->new->utf8->decode($raw) };
    my $audio = ref $res eq 'HASH' ? $res->{audioContent} : undef;
    unless (defined $audio && $audio ne '') {
        my $why = ref $res eq 'HASH' && ref $res->{error} eq 'HASH' ? ($res->{error}{message} // '') : substr($raw, 0, 300);
        fail("音声化の応答に音声がありません: $why\n");
    }
    open my $fh, '>:raw', $out or fail("書けません: $out\n");
    print $fh decode_base64($audio);
    close $fh;
}

# generateContent の応答から音声を取り出す。音声が複数の parts に分かれていれば、WAV の中身をつないで1つの WAV にする
sub generate_audio {
    my ($out) = @_;
    fail("使い方: generate-audio <出力の .wav>\n") unless defined $out;
    binmode STDIN, ':raw';
    local $/;
    my $raw = <STDIN> // '';
    my $res = eval { JSON::PP->new->utf8->decode($raw) };
    my $cand = ref $res eq 'HASH' && ref $res->{candidates} eq 'ARRAY' ? $res->{candidates}[0] : undef;
    my @audio = map { decode_base64($_->{inlineData}{data}) }
        grep { ref $_->{inlineData} eq 'HASH' && ($_->{inlineData}{data} // '') ne '' }
        @{ ref $cand eq 'HASH' && ref $cand->{content} eq 'HASH' ? $cand->{content}{parts} // [] : [] };
    unless (@audio) {
        my $why = ref $res eq 'HASH' && ref $res->{error} eq 'HASH' ? ($res->{error}{message} // '')
            : ref $cand eq 'HASH' && $cand->{finishReason} ? "finishReason=$cand->{finishReason}"
            : substr($raw, 0, 300);
        fail("音声化の応答に音声がありません: $why\n");
    }
    my $wav = @audio == 1 ? $audio[0] : join_wavs(@audio);
    open my $fh, '>:raw', $out or fail("書けません: $out\n");
    print $fh $wav;
    close $fh;

    my $u = ref $res->{usageMetadata} eq 'HASH' ? $res->{usageMetadata} : {};
    my ($audio_tokens) = map { $_->{tokenCount} // 0 } grep { ($_->{modality} // '') eq 'AUDIO' } @{ $u->{candidatesTokensDetails} // [] };
    (my $usage = $out) =~ s/\.wav$//;
    open my $uh, '>', "$usage.usage" or fail("書けません: $usage.usage\n");
    printf $uh "%d\t%d\t%d\n", $u->{promptTokenCount} // 0, $u->{candidatesTokenCount} // 0, $audio_tokens // 0;
    close $uh;
}

# WAV の data のかたまりの中身を返す
sub wav_data {
    my ($w) = @_;
    fail("WAV ではない音声が返りました\n") unless substr($w, 0, 4) eq 'RIFF' && substr($w, 8, 4) eq 'WAVE';
    my $pos = 12;
    while ($pos + 8 <= length $w) {
        my ($id, $len) = (substr($w, $pos, 4), unpack('V', substr($w, $pos + 4, 4)));
        return substr($w, $pos + 8, $len) if $id eq 'data';
        $pos += 8 + $len + ($len % 2);
    }
    fail("WAV に data がありません\n");
}

# 同じ形式の WAV をつなぐ。頭（fmt）は1つめのものを使う
sub join_wavs {
    my @w = @_;
    my $pcm = join '', map { wav_data($_) } @w;
    my $first = $w[0];
    my $fmt_pos = index($first, 'fmt ');
    fail("WAV に fmt がありません\n") if $fmt_pos < 0;
    my $fmt_len = unpack('V', substr($first, $fmt_pos + 4, 4));
    my $fmt = substr($first, $fmt_pos, 8 + $fmt_len);
    return 'RIFF' . pack('V', 4 + length($fmt) + 8 + length $pcm) . 'WAVE' . $fmt . 'data' . pack('V', length $pcm) . $pcm;
}

sub concat_list {
    my ($count, $gap) = @_;
    fail("使い方: concat-list <件数> <間の無音>\n") unless defined $gap && $count =~ /^\d+$/;
    $gap = decode('UTF-8', $gap);
    return join '', map { ($_ > 1 ? "file '$gap'\n" : '') . sprintf("file '%04d.wav'\n", $_) } 1 .. $count;
}

# 誤りを出して 1 で終える（die は 255 で終わるため）
sub fail {
    print STDERR @_;
    exit 1;
}
