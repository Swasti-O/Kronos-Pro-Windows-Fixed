Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$cur = if (Test-Path $args[0]) { [IO.File]::ReadAllText($args[0]) } else { "" }; $out = $args[1]
$bc = New-Object System.Windows.Media.BrushConverter
$w = New-Object System.Windows.Window; $w.Width=380; $w.Height=132; $w.WindowStartupLocation="CenterScreen"; $w.WindowStyle="None"; $w.ResizeMode="NoResize"; $w.Topmost=$true; $w.ShowInTaskbar=$false; $w.Background=$bc.ConvertFromString("#0F172A")
$brd = New-Object System.Windows.Controls.Border; $brd.BorderBrush=$bc.ConvertFromString("#38BDF8"); $brd.BorderThickness="1.5"; $brd.Padding="16,12"
$sp = New-Object System.Windows.Controls.StackPanel
$lbl = New-Object System.Windows.Controls.TextBlock; $lbl.Text="CUSTOM BRAND / TAGLINE (use | for 2 lines)"; $lbl.Foreground=$bc.ConvertFromString("#94A3B8"); $lbl.FontFamily="Segoe UI"; $lbl.FontWeight="Bold"; $lbl.FontSize=10.5; $lbl.Margin="0,0,0,8"
$tb = New-Object System.Windows.Controls.TextBox; $tb.Text=$cur; $tb.Height=32; $tb.Padding="8,5"; $tb.Background=$bc.ConvertFromString("#1E293B"); $tb.Foreground="White"; $tb.CaretBrush="White"; $tb.BorderBrush=$bc.ConvertFromString("#475569"); $tb.FontFamily="Segoe UI"; $tb.FontSize=12.5
$row = New-Object System.Windows.Controls.StackPanel; $row.Orientation="Horizontal"; $row.HorizontalAlignment="Right"; $row.Margin="0,10,0,0"
$b1 = New-Object System.Windows.Controls.Button; $b1.Content="Cancel"; $b1.Width=72; $b1.Height=26; $b1.Margin="0,0,8,0"; $b1.Background=$bc.ConvertFromString("#1E293B"); $b1.Foreground="LightGray"; $b1.BorderThickness=0; $b1.Add_Click({$w.Close()})
$b2 = New-Object System.Windows.Controls.Button; $b2.Content="Apply"; $b2.Width=76; $b2.Height=26; $b2.Background=$bc.ConvertFromString("#0284C7"); $b2.Foreground="White"; $b2.FontWeight="SemiBold"; $b2.BorderThickness=0; $b2.Add_Click({[IO.File]::WriteAllText($out,$tb.Text);$w.Close()})
$tb.Add_KeyDown({param($s,$e) if($e.Key -eq "Return"){[IO.File]::WriteAllText($out,$tb.Text);$w.Close()}elseif($e.Key -eq "Escape"){$w.Close()}})
$w.Add_Loaded({$w.Activate(); $tb.Focus(); $tb.SelectAll()})
$row.Children.Add($b1)|Out-Null; $row.Children.Add($b2)|Out-Null; $sp.Children.Add($lbl)|Out-Null; $sp.Children.Add($tb)|Out-Null; $sp.Children.Add($row)|Out-Null; $brd.Child=$sp; $w.Content=$brd; $null=$w.ShowDialog()
